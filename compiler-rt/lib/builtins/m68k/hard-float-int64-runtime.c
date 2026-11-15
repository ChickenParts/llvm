//===-- hard-float-int64-runtime.c - Strict M68k 64-bit conversions ------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-int64.h"

extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);

static uint64_t int_to_fp(uint32_t high, uint32_t low, unsigned mode,
                          unsigned width, unsigned is_signed) {
  if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned inexact;
  uint64_t bits = __m68k_i64_to_fp_bits(((uint64_t)high << 32) | low,
                                       width, mode, is_signed, &inexact);
  if (inexact)
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  if (width == 32)
    __m68k_strict_ccsf((uint32_t)bits);
  else
    __m68k_strict_ccdf(bits);
  return bits;
}

uint32_t __m68k_strict_floatdisf_raw(uint32_t high, uint32_t low, unsigned mode) {
  return (uint32_t)int_to_fp(high, low, mode, 32, 1);
}
uint32_t __m68k_strict_floatundisf_raw(uint32_t high, uint32_t low, unsigned mode) {
  return (uint32_t)int_to_fp(high, low, mode, 32, 0);
}
uint64_t __m68k_strict_floatdidf_raw(uint32_t high, uint32_t low, unsigned mode) {
  return int_to_fp(high, low, mode, 64, 1);
}
uint64_t __m68k_strict_floatundidf_raw(uint32_t high, uint32_t low, unsigned mode) {
  return int_to_fp(high, low, mode, 64, 0);
}

static uint64_t fp_to_int(uint64_t bits, unsigned width, unsigned is_unsigned) {
  unsigned flags;
  uint64_t result = __m68k_fp_to_i64_bits(bits, width, is_unsigned, &flags);
  if (flags == M68K_I64_SNAN) {
    if (width == 32) {
      // Widen a binary32 NaN's representation, preserving its signaling bit
      // and payload for the maintained double-format exception raiser.
      uint32_t value = (uint32_t)bits;
      __m68k_strict_raise_snan((value & 0x80000000U) | 0x7ff00000U |
                                   ((value & 0x7fffffU) >> 3),
                               value << 29);
    } else {
      __m68k_strict_raise_snan((uint32_t)(bits >> 32), (uint32_t)bits);
    }
  } else if (flags == M68K_I64_INVALID) {
    __m68k_strict_raise_invalid();
  } else if (flags == M68K_I64_INEXACT) {
    __m68k_strict_raise_inexact();
  } else {
    __m68k_strict_clear_current();
  }
  return result;
}

uint64_t __m68k_strict_fixsfdi_bits(uint32_t bits) {
  return fp_to_int(bits, 32, 0);
}
uint64_t __m68k_strict_fixunssfdi_bits(uint32_t bits) {
  return fp_to_int(bits, 32, 1);
}
uint64_t __m68k_strict_fixdfdi_bits(uint32_t high, uint32_t low) {
  return fp_to_int(((uint64_t)high << 32) | low, 64, 0);
}
uint64_t __m68k_strict_fixunsdfdi_bits(uint32_t high, uint32_t low) {
  return fp_to_int(((uint64_t)high << 32) | low, 64, 1);
}
