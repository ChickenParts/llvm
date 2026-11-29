// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/time/clock.h"
#include "hdr/errno_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
LLVM_LIBC_FUNCTION(clock_t, clock, ()) {
  // DOS provides no trustworthy per-process CPU-time counter.
  libc_errno = ENOTSUP;
  return static_cast<clock_t>(-1);
}
} // namespace LIBC_NAMESPACE_DECL
