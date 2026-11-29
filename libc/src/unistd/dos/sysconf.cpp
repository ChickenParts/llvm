// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/unistd/sysconf.h"

#include "hdr/errno_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "startup/dos/startup.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(long, sysconf, (int name)) {
  if (name != _SC_PAGESIZE) {
    libc_errno = EINVAL;
    return -1;
  }
  const unsigned size = __llvm_libc_dos_page_size();
  if (!size) {
    libc_errno = ENOTSUP;
    return -1;
  }
  return size;
}

} // namespace LIBC_NAMESPACE_DECL
