//===-- DOS32 implementation of getpid ------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/getpid.h"

#include "src/__support/common.h"

extern "C" int __llvm_libc_dos_get_psp();

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(pid_t, getpid, ()) {
  return static_cast<pid_t>(__llvm_libc_dos_get_psp());
}

} // namespace LIBC_NAMESPACE_DECL
