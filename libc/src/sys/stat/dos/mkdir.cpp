//===-- DOS implementation of mkdir --------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/sys/stat/mkdir.h"

#include "hdr/errno_macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, mkdir, (const char *path, mode_t mode)) {
  if (!path) {
    libc_errno = EINVAL;
    return -1;
  }
  if (static_cast<unsigned long>(mode) & ~0777UL) {
    libc_errno = ENOTSUP;
    return -1;
  }
  return __llvm_libc_dos_mkdir(path, dos::applyUmask(mode));
}

} // namespace LIBC_NAMESPACE_DECL
