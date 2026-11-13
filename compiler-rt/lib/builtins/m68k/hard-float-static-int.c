//===-- hard-float-static-int.c - Explicit integer-to-float rounding
//-------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_clear_current(void);

// Mode values match llvm::RoundingMode: zero, nearest-even, positive,
// negative and nearest-away. The caller never passes Dynamic or Invalid.
static uint32_t convert(uint32_t value, uint32_t mode, int is_signed) {
  uint32_t negative = is_signed && (value >> 31);
  uint32_t magnitude = negative ? 0U - value : value;
  if (!magnitude) {
    __m68k_strict_clear_current();
    return 0;
  }
  unsigned n = 32U - (unsigned)__builtin_clz(magnitude);
  unsigned shift = n > 24 ? n - 24 : 0;
  uint32_t q = magnitude >> shift;
  uint32_t remainder = magnitude & ((1U << shift) - 1);
  if (remainder) {
    uint32_t half = 1U << (shift - 1);
    int increment =
        (mode == 1 && (remainder > half || (remainder == half && (q & 1)))) ||
        (mode == 2 && !negative) || (mode == 3 && negative) ||
        (mode == 4 && remainder >= half);
    q += increment;
    if (q == (1U << 24)) {
      q >>= 1;
      ++n;
    }
    __m68k_strict_raise_inexact();
  } else {
    __m68k_strict_clear_current();
  }
  uint32_t significand = shift ? q : q << (24 - n);
  return (negative << 31) | ((n - 1 + 127) << 23) | (significand & 0x7fffffU);
}

uint32_t __m68k_strict_floatsisf_mode_bits(uint32_t value, uint32_t mode) {
  return convert(value, mode, 1);
}
uint32_t __m68k_strict_floatunsisf_mode_bits(uint32_t value, uint32_t mode) {
  return convert(value, mode, 0);
}
