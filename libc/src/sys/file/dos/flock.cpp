// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/sys/file/flock.h"
#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-file-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
LLVM_LIBC_FUNCTION(int, flock, (int fd, int operation)) {
  int flags;
  const int result = dos::getHandleStatusFlags(fd, flags);
  if (result < 0) {
    libc_errno = -result;
    return -1;
  }
  const int mode = operation & ~LOCK_NB;
  if (mode != LOCK_SH && mode != LOCK_EX && mode != LOCK_UN) {
    libc_errno = EINVAL;
    return -1;
  }
  // DOS byte-range locks are mandatory and depend on the provider. A safe,
  // interoperable advisory protocol has not yet been qualified.
  libc_errno = ENOTSUP;
  return -1;
}
} // namespace LIBC_NAMESPACE_DECL
