//===-- hard-float-int-double.c - Strict integer to binary64 bits --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_ccdf(uint64_t);

// Every 32-bit integer is exact in binary64. No FP register, rounding-mode
// change or host floating-point operation is needed, even for INT32_MIN.
static uint64_t convert(uint32_t value, int is_signed) {
  uint32_t negative = is_signed && (value >> 31);
  uint32_t magnitude = negative ? 0U - value : value;
  uint64_t bits = 0;
  if (magnitude) {
    unsigned n = 32U - (unsigned)__builtin_clz(magnitude);
    bits = ((uint64_t)negative << 63) | ((uint64_t)(n - 1 + 1023) << 52) |
           (((uint64_t)magnitude << (53 - n)) & UINT64_C(0x000fffffffffffff));
  }
  __m68k_strict_clear_current();
  __m68k_strict_ccdf(bits);
  return bits;
}

uint64_t __m68k_strict_floatsidf_raw(uint32_t value) {
  return convert(value, 1);
}

uint64_t __m68k_strict_floatunsidf_raw(uint32_t value) {
  return convert(value, 0);
}
