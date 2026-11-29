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

namespace LIBC_NAMESPACE_DECL {
extern "C" int __llvm_libc_dos_dispatch_sleep_signal(void);

LLVM_LIBC_FUNCTION(unsigned int, sleep, (unsigned int seconds)) {
  if (!seconds)
    return 0;
  timespec start{};
  if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &start) != 0)
    return seconds;
  unsigned int remaining = seconds;
  for (;;) {
    if (__llvm_libc_dos_dispatch_sleep_signal()) {
      libc_errno = EINTR;
      return remaining;
    }
    const int error = dos::waitForIOProgress();
    timespec now{};
    if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &now) != 0)
      return remaining;
    // Monotonic time_t is nonnegative and the initial sample cannot exceed
    // the current one. Avoid forming a potentially overflowing deadline.
    auto elapsed = now.tv_sec - start.tv_sec;
    if (now.tv_nsec < start.tv_nsec)
      --elapsed;
    if (elapsed >= static_cast<decltype(elapsed)>(seconds))
      return 0;
    if (elapsed > 0)
      remaining = seconds - static_cast<unsigned int>(elapsed);
    if (error) {
      libc_errno = error;
      return remaining;
    }
  }
}
} // namespace LIBC_NAMESPACE_DECL
