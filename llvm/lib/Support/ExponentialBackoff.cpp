//===- llvm/Support/ExponentialBackoff.h ------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Support/ExponentialBackoff.h"
#if defined(_WIN32) && !LLVM_ENABLE_THREADS
#include "llvm/Support/Windows/WindowsSupport.h"
#elif !defined(LLVM_ON_DOS)
#include <thread>
#endif

using namespace llvm;

bool ExponentialBackoff::waitForNextAttempt() {
  auto Now = std::chrono::steady_clock::now();
  if (Now >= EndTime)
    return false;

  duration CurMaxWait = std::min(MinWait * CurrentMultiplier, MaxWait);
#if defined(LLVM_ON_DOS)
  // Native DOS is single-threaded and has no configured random_device
  // backend. Preserve exponential retry spacing without pretending to have
  // random entropy or a thread sleep primitive.
  duration WaitDuration = std::min(CurMaxWait, EndTime - Now);
#else
  std::uniform_int_distribution<uint64_t> Dist(MinWait.count(),
                                               CurMaxWait.count());
  // Use random_device directly instead of a PRNG as uniform_int_distribution
  // often only takes a few samples anyway.
  duration WaitDuration = std::min(duration(Dist(RandDev)), EndTime - Now);
#endif
  if (CurMaxWait < MaxWait)
    CurrentMultiplier *= 2;
#if defined(LLVM_ON_DOS)
  // DOS exposes no thread sleep service in this single-threaded profile. Use
  // the real BIOS monotonic counter and wait for the requested interval.
  const auto WaitEnd = std::chrono::steady_clock::now() + WaitDuration;
  while (std::chrono::steady_clock::now() < WaitEnd) {
  }
#elif defined(_WIN32) && !LLVM_ENABLE_THREADS
  using Milliseconds = std::chrono::milliseconds;
  const auto WaitMS = std::chrono::ceil<Milliseconds>(WaitDuration).count();
  constexpr Milliseconds::rep MaxSleep = INFINITE - 1;
  ::Sleep(static_cast<DWORD>(std::min(WaitMS, MaxSleep)));
#else
  std::this_thread::sleep_for(WaitDuration);
#endif
  return true;
}
