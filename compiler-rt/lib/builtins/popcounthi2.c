//===-- popcounthi2.c - Implement __popcounthi2 ---------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "int_lib.h"

// Returns: count of 1 bits
COMPILER_RT_ABI int __popcounthi2(uint16_t a) {
  int count = 0;
  while (a) {
    count += a & 1;
    a >>= 1;
  }
  return count;
}
