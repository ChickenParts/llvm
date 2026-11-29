//===-- Implementation of difftime function -------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/time/difftime.h"
#include "src/__support/CPP/type_traits/make_unsigned.h"
#include "src/__support/common.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(double, difftime, (time_t end, time_t beginning)) {
  using UnsignedTime = cpp::make_unsigned_t<time_t>;
  if (end >= beginning)
    return static_cast<double>(static_cast<UnsignedTime>(end) -
                               static_cast<UnsignedTime>(beginning));
  return -static_cast<double>(static_cast<UnsignedTime>(beginning) -
                              static_cast<UnsignedTime>(end));
}

} // namespace LIBC_NAMESPACE_DECL
