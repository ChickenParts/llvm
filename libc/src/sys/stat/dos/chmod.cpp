//===-- DOS implementation of chmod -------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/sys/stat/chmod.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, chmod, (const char *path, mode_t mode)) {
  // File type bits from stat are ignored. DOS represents permissions by a
  // single read-only attribute and cannot represent the special mode bits.
  if (static_cast<unsigned long>(mode) & ~(0777UL | S_IFMT)) {
    libc_errno = ENOTSUP;
    return -1;
  }
  return __llvm_libc_dos_set_readonly(path, (mode & 0222) == 0);
}

} // namespace LIBC_NAMESPACE_DECL
