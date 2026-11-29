// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/time/clock_getres.h"
#include "hdr/errno_macros.h"
#include "hdr/time_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
LLVM_LIBC_FUNCTION(int, clock_getres, (clockid_t id, timespec *res)) {
  long nanoseconds;
  if (id == CLOCK_REALTIME)
    nanoseconds = 10000000L;
  else if (id == CLOCK_MONOTONIC)
    // Round the 65536/1193182-second BIOS tick up to whole nanoseconds.
    nanoseconds = 54925402L;
  else {
    libc_errno = EINVAL;
    return -1;
  }
  if (res) {
    res->tv_sec = 0;
    res->tv_nsec = nanoseconds;
  }
  return 0;
}
} // namespace LIBC_NAMESPACE_DECL
