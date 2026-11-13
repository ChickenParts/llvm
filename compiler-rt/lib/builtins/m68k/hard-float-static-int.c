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

static uint32_t dynamic_mode(void) {
  uint32_t fpcr;
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  static const unsigned modes[] = {1, 0, 3, 2};
  return modes[(fpcr >> 4) & 3];
}
extern void __m68k_strict_ccsf(uint32_t);

uint32_t __m68k_strict_floatsisf_raw(uint32_t value, uint32_t mode) {
  uint32_t result = convert(value, mode == 5 ? dynamic_mode() : mode, 1);
  __m68k_strict_ccsf(result);
  return result;
}
uint32_t __m68k_strict_floatunsisf_raw(uint32_t value, uint32_t mode) {
  uint32_t result = convert(value, mode == 5 ? dynamic_mode() : mode, 0);
  __m68k_strict_ccsf(result);
  return result;
}
uint32_t __m68k_strict_floatsisf_dynamic_bits(uint32_t value) {
  return convert(value, dynamic_mode(), 1);
}
uint32_t __m68k_strict_floatunsisf_dynamic_bits(uint32_t value) {
  return convert(value, dynamic_mode(), 0);
}

/* Every 32-bit integer has an exact extended representation. */
static void integer_extended(uint32_t value, int is_signed, uint32_t out[3]) {
  uint32_t negative = is_signed && (value >> 31);
  uint32_t magnitude = negative ? 0U - value : value;
  __m68k_strict_clear_current();
  if (!magnitude) {
    out[0] = out[1] = out[2] = 0;
    return;
  }
  unsigned n = 32U - (unsigned)__builtin_clz(magnitude);
  uint64_t significand = (uint64_t)magnitude << (64 - n);
  out[0] = (negative << 31) | ((n - 1 + 16383) << 16);
  out[1] = (uint32_t)(significand >> 32);
  out[2] = (uint32_t)significand;
}
void __m68k_strict_floatsidf_extended(uint32_t value, uint32_t out[3]) {
  integer_extended(value, 1, out);
}
void __m68k_strict_floatunsidf_extended(uint32_t value, uint32_t out[3]) {
  integer_extended(value, 0, out);
}
