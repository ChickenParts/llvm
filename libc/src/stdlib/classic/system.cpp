//===-- Classic Macintosh implementation of system ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/stdlib/system.h"

#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, system, (const char *command)) {
  // Classic Mac OS has no command processor. A null query therefore reports
  // unavailable and a real request fails without attempting to interpret it.
  return command == nullptr ? 0 : -1;
}

} // namespace LIBC_NAMESPACE_DECL
