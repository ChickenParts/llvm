//===-- DOS32 implementation of internal clock_gettime ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/__support/time/clock_gettime.h"

#include "hdr/errno_macros.h"
#include "hdr/time_macros.h"
#include "src/__support/CPP/limits.h"
#include "src/__support/error_or.h"
#include "src/__support/macros/config.h"

#include <stdint.h>

namespace LIBC_NAMESPACE_DECL {
namespace {

// The IBM-compatible BIOS timer increments this counter at approximately
// 18.2 Hz and resets it at 0x1800B0 ticks. Keep this in sync with the BIOS
// rollover value rather than deriving it from the rounded tick frequency.
constexpr uint32_t BIOS_TICKS_PER_DAY = 0x1800b0;
constexpr uint32_t BIOS_TICK_OFFSET = 0x6c;
constexpr uint32_t BIOS_MIDNIGHT_FLAG_OFFSET = 0x70;
constexpr uint32_t BIOS_DATA_AREA_BASE = 0x400;
constexpr uint32_t BIOS_DATA_AREA_LIMIT = 0xffff;
constexpr uint16_t DPMI_DATA_SELECTOR_ACCESS = 0x4090;

// This clock uses the host's BIOS data area directly. INT 1Ah/AH=00 is not a
// suitable read interface because it clears the midnight flag DOS uses to
// update its date.
bool dpmiAllocateSelector(uint16_t &selector) {
  uint16_t function = 0x0000;
  uint16_t count = 1;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(function), "+c"(count)
               :
               : "cc", "memory");
  if (failed)
    return false;
  selector = function;
  return selector != 0;
}

bool dpmiSetDescriptorAccess(uint16_t selector, uint16_t access) {
  uint16_t function = 0x0009;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(function)
               : "b"(selector), "c"(access)
               : "cc", "memory");
  return !failed;
}

bool dpmiSetDescriptorField(uint16_t function, uint16_t selector,
                            uint32_t value) {
  uint16_t ax = function;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(ax)
               : "b"(selector), "c"(value >> 16), "d"(value)
               : "cc", "memory");
  return !failed;
}

void dpmiFreeSelector(uint16_t selector) {
  uint16_t function = 0x0001;
  asm volatile("int $0x31" : "+a"(function) : "b"(selector) : "cc", "memory");
}

struct BIOSDataAreaMapping {
  uint16_t Selector;
  bool Available;
};

BIOSDataAreaMapping createBIOSDataAreaMapping() {
  BIOSDataAreaMapping mapping{};
  if (!dpmiAllocateSelector(mapping.Selector))
    return mapping;

  // DPMI requires the descriptor privilege to match the client's code
  // privilege. Keep the mapping present, read-only, and 32-bit.
  uint16_t codeSelector;
  asm volatile("movw %%cs, %0" : "=r"(codeSelector));
  const uint16_t access = DPMI_DATA_SELECTOR_ACCESS | ((codeSelector & 3) << 5);
  if (!dpmiSetDescriptorAccess(mapping.Selector, access) ||
      !dpmiSetDescriptorField(0x0007, mapping.Selector, BIOS_DATA_AREA_BASE) ||
      !dpmiSetDescriptorField(0x0008, mapping.Selector, BIOS_DATA_AREA_LIMIT)) {
    dpmiFreeSelector(mapping.Selector);
    mapping.Selector = 0;
    return mapping;
  }

  mapping.Available = true;
  return mapping;
}

const BIOSDataAreaMapping &getBIOSDataAreaMapping() {
  // DOS32 libc is built single-threaded. Keep this initialization explicit so
  // a C-only runtime link does not need C++ static-initialization guards. The
  // selector is process-owned and is released by the DPMI host at exit.
  static BIOSDataAreaMapping mapping = {};
  static bool initialized = false;
  if (!initialized) {
    mapping = createBIOSDataAreaMapping();
    initialized = true;
  }
  return mapping;
}

struct BIOSClockSample {
  uint32_t Ticks;
  bool MidnightPending;
};

bool readBIOSClockSample(BIOSClockSample &sample) {
  const auto &mapping = getBIOSDataAreaMapping();
  if (!mapping.Available)
    return false;

  uint32_t ticks;
  unsigned char midnightPending;
  // Read the tick count and flag without invoking a BIOS/DOS time service.
  // Preserve FS because startup reserves it for conventional-memory access.
  asm volatile("pushl %%fs\n\t"
               "movw %w2, %%fs\n\t"
               "movl %%fs:%c3, %0\n\t"
               "movb %%fs:%c4, %1\n\t"
               "popl %%fs"
               : "=r"(ticks), "=q"(midnightPending)
               : "r"(mapping.Selector), "i"(BIOS_TICK_OFFSET),
                 "i"(BIOS_MIDNIGHT_FLAG_OFFSET)
               : "memory");
  if (ticks >= BIOS_TICKS_PER_DAY)
    return false;

  sample = {ticks, midnightPending != 0};
  return true;
}

struct TickAccumulator {
  uint64_t ElapsedTicks = 0;
  uint32_t PreviousTicks = 0;
  bool Initialized = false;
};

constexpr uint64_t ticksSincePreviousSample(uint32_t previous, uint32_t current,
                                            bool midnightPending) {
  if (current >= previous)
    return current - previous;
  if (!midnightPending)
    return 0;
  return BIOS_TICKS_PER_DAY - previous + current;
}

// The BIOS exposes only a one-bit midnight indication. This code does not
// consume it; another DOS time service may clear it first. A pending bit also
// cannot count multiple unobserved days. If a counter reset is not accompanied
// by the flag, reanchor without counting that interval rather than interpreting
// an arbitrary backward adjustment as a full-day wrap. A DOS/BIOS time change
// that moves the tick counter forward is indistinguishable from a sparse sample
// of that length, so the interval cannot be classified without another steady
// clock source.
static_assert(ticksSincePreviousSample(BIOS_TICKS_PER_DAY - 1, 0, true) == 1);
static_assert(ticksSincePreviousSample(100, 50, false) == 0);
static_assert(ticksSincePreviousSample(100, 125, false) == 25);

bool getMonotonicTime(timespec *ts) {
  BIOSClockSample sample{};
  if (!readBIOSClockSample(sample))
    return false;

  static TickAccumulator accumulator;
  if (accumulator.Initialized) {
    const uint64_t delta = ticksSincePreviousSample(
        accumulator.PreviousTicks, sample.Ticks, sample.MidnightPending);
    if (delta > UINT64_MAX - accumulator.ElapsedTicks)
      return false;
    accumulator.ElapsedTicks += delta;
  } else {
    accumulator.Initialized = true;
  }
  accumulator.PreviousTicks = sample.Ticks;

  // One BIOS tick is 65536 / 1193182 seconds. Split only after multiplying
  // by 65536 so long runtimes retain the source's fractional tick precision.
  constexpr uint64_t PIT_HZ = 1193182;
  if (accumulator.ElapsedTicks > UINT64_MAX / 65536)
    return false;
  const uint64_t numerator = accumulator.ElapsedTicks * 65536;
  const uint64_t seconds = numerator / PIT_HZ;
  if (seconds >
      static_cast<uint64_t>(cpp::numeric_limits<decltype(ts->tv_sec)>::max()))
    return false;
  ts->tv_sec = static_cast<decltype(ts->tv_sec)>(seconds);
  ts->tv_nsec = static_cast<decltype(ts->tv_nsec)>((numerator % PIT_HZ) *
                                                   1000000000ULL / PIT_HZ);
  return true;
}

} // namespace

extern "C" bool __llvm_libc_timespec_get_utc(struct timespec *ts);

namespace internal {

ErrorOr<int> clock_gettime(clockid_t clockid, timespec *ts) {
  if (!ts)
    return Error(EINVAL);

  if (clockid == CLOCK_REALTIME) {
    if (!__llvm_libc_timespec_get_utc(ts))
      return Error(EIO);
    return 0;
  }
  if (clockid == CLOCK_MONOTONIC) {
    if (!getMonotonicTime(ts))
      return Error(EIO);
    return 0;
  }
  return Error(EINVAL);
}

} // namespace internal
} // namespace LIBC_NAMESPACE_DECL
