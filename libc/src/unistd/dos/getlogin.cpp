//===-- DOS implementation of getlogin ----------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/getlogin.h"

#include "hdr/errno_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/stdlib/getenv.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(char *, getlogin, ()) {
  // DOS has no login database, so use an explicitly supplied account name.
  char *name = LIBC_NAMESPACE::getenv("USERNAME");
  if (!name || !*name)
    name = LIBC_NAMESPACE::getenv("USER");
  if (name && *name)
    return name;
  libc_errno = ENXIO;
  return nullptr;
}

} // namespace LIBC_NAMESPACE_DECL
