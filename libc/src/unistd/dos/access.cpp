//===-- DOS32 implementation of access -------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/access.h"

#include "hdr/errno_macros.h"
#include "hdr/types/struct_stat.h"
#include "hdr/unistd_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/sys/stat/stat.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, access, (const char *path, int mode)) {
  if (mode & ~(R_OK | W_OK | X_OK)) {
    libc_errno = EINVAL;
    return -1;
  }

  struct stat status;
  if (stat(path, &status) != 0)
    return -1;

  if ((mode & R_OK) && !(status.st_mode & (S_IRUSR | S_IRGRP | S_IROTH))) {
    libc_errno = EACCES;
    return -1;
  }
  if ((mode & W_OK) && !(status.st_mode & (S_IWUSR | S_IWGRP | S_IWOTH))) {
    libc_errno = EACCES;
    return -1;
  }
  if ((mode & X_OK) && !(status.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH))) {
    libc_errno = EACCES;
    return -1;
  }

  return 0;
}

} // namespace LIBC_NAMESPACE_DECL
