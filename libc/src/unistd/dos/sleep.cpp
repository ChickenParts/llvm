// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/unistd/sleep.h"
#include "hdr/errno_macros.h"
#include "hdr/time_macros.h"
#include "hdr/types/struct_timespec.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"
#include "src/time/clock_gettime.h"
#include "src/time/nanosleep.h"

namespace LIBC_NAMESPACE_DECL {
extern "C" int __llvm_libc_dos_dispatch_sleep_signal(void);

namespace {

constexpr long NANOSECONDS_PER_SECOND = 1000000000L;

int waitForSleep(const timespec &request, timespec &remaining) {
  remaining = request;
  if (request.tv_sec == 0 && request.tv_nsec == 0)
    return 0;

  timespec start{};
  if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &start) != 0)
    return -1;
  for (;;) {
    const int error = __llvm_libc_dos_dispatch_sleep_signal()
                          ? EINTR
                          : dos::waitForIOProgress();
    timespec now{};
    if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &now) != 0)
      return -1;
    // Monotonic time_t is nonnegative and the initial sample cannot exceed
    // the current one. Avoid forming a potentially overflowing deadline.
    time_t seconds = now.tv_sec - start.tv_sec;
    long nanoseconds = now.tv_nsec - start.tv_nsec;
    if (nanoseconds < 0) {
      --seconds;
      nanoseconds += NANOSECONDS_PER_SECOND;
    }
    if (seconds > request.tv_sec ||
        (seconds == request.tv_sec && nanoseconds >= request.tv_nsec))
      return 0;

    remaining = {request.tv_sec - seconds, request.tv_nsec - nanoseconds};
    if (remaining.tv_nsec < 0) {
      --remaining.tv_sec;
      remaining.tv_nsec += NANOSECONDS_PER_SECOND;
    }
    if (error) {
      libc_errno = error;
      return -1;
    }
  }
}

} // namespace

LLVM_LIBC_FUNCTION(unsigned int, sleep, (unsigned int seconds)) {
  timespec remaining;
  if (waitForSleep({seconds, 0}, remaining) == 0)
    return 0;
  return static_cast<unsigned int>(remaining.tv_sec) + (remaining.tv_nsec != 0);
}

LLVM_LIBC_FUNCTION(int, nanosleep, (const timespec *request, timespec *remaining)) {
  if (!request) {
    libc_errno = EFAULT;
    return -1;
  }
  const timespec duration = *request;
  if (duration.tv_sec < 0 || duration.tv_nsec < 0 ||
      duration.tv_nsec >= NANOSECONDS_PER_SECOND) {
    libc_errno = EINVAL;
    return -1;
  }
  timespec unfinished;
  const int result = waitForSleep(duration, unfinished);
  if (result < 0 && libc_errno == EINTR && remaining)
    *remaining = unfinished;
  return result;
}

} // namespace LIBC_NAMESPACE_DECL
