//===-- DOS implementation of fchmod -------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/sys/stat/fchmod.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, fchmod, (int fd, mode_t mode)) {
  // Ignore file type bits from stat. FAT cannot represent POSIX special mode
  // bits, so reject them rather than reporting a partial success.
  if (static_cast<unsigned long>(mode) & ~(0777UL | S_IFMT)) {
    libc_errno = ENOTSUP;
    return -1;
  }
  return dos::setHandleReadOnly(fd, (mode & 0222) == 0);
}

} // namespace LIBC_NAMESPACE_DECL
