//===-- DOS implementation of chown -------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/chown.h"

#include "hdr/errno_macros.h"
#include "hdr/types/struct_stat.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/sys/stat/stat.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, chown, (const char *path, uid_t owner, gid_t group)) {
  struct stat status;
  if (LIBC_NAMESPACE::stat(path, &status) != 0)
    return -1;

  const uid_t unchanged_owner = static_cast<uid_t>(-1);
  const gid_t unchanged_group = static_cast<gid_t>(-1);
  // DOS stat exposes only the fixed single-user 0/0 identity.
  if ((owner == 0 || owner == unchanged_owner) &&
      (group == 0 || group == unchanged_group))
    return 0;

  libc_errno = ENOTSUP;
  return -1;
}

} // namespace LIBC_NAMESPACE_DECL
