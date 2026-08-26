//===-- Classic Macintosh implementation of internal exit -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/__support/OSUtil/exit.h"
#include "src/__support/macros/config.h"

#include <MacTraps.h>

namespace LIBC_NAMESPACE_DECL {
namespace internal {

[[noreturn]] void exit(int status) {
  (void)status;
  MacExitToShell();
}

} // namespace internal
} // namespace LIBC_NAMESPACE_DECL
