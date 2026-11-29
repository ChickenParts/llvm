//===-- DOS implementation of identity functions ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/getegid.h"
#include "src/unistd/geteuid.h"
#include "src/unistd/getgid.h"
#include "src/unistd/getuid.h"

#include "src/__support/common.h"

namespace LIBC_NAMESPACE_DECL {

// FAT stores no ownership metadata, so DOS stat uses the fixed 0/0 identity.
LLVM_LIBC_FUNCTION(uid_t, getuid, ()) { return 0; }
LLVM_LIBC_FUNCTION(uid_t, geteuid, ()) { return 0; }
LLVM_LIBC_FUNCTION(gid_t, getgid, ()) { return 0; }
LLVM_LIBC_FUNCTION(gid_t, getegid, ()) { return 0; }

} // namespace LIBC_NAMESPACE_DECL
