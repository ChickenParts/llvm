//===-- DOS32 rand and srand ------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/__support/common.h"
#include "src/stdlib/rand.h"
#include "src/stdlib/srand.h"

#include <stdint.h>

namespace LIBC_NAMESPACE_DECL {

// DOS32 runs a single task or cooperatively scheduled threads. Neither of
// these functions yields, so the process-wide state requires no atomic
// compare-exchange instruction.
static uint32_t next = 1;

LLVM_LIBC_FUNCTION(void, srand, (unsigned int seed)) {
  // Xorshift's all-zero state is absorbing. Give seed zero a reproducible
  // nonzero initial state instead.
  next = seed ? seed : UINT32_MAX;
}

LLVM_LIBC_FUNCTION(int, rand, (void)) {
  // Use LLVM libc's existing 32-bit xorshift/multiply recurrence.
  uint32_t x = next;
  x ^= x >> 13;
  x ^= x << 27;
  x ^= x >> 5;
  next = x;
  return static_cast<int>((x * UINT32_C(1597334677)) & RAND_MAX);
}

} // namespace LIBC_NAMESPACE_DECL
