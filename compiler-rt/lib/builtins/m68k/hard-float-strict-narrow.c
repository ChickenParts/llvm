//===-- hard-float-strict-narrow.c - M68k raw-bit rounding ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_raise_tiny_exact(void);
extern void __m68k_strict_raise_tiny_inexact(void);
extern void __m68k_strict_raise_overflow(void);
extern void __m68k_strict_clear_current(void);
/* Mode values follow LLVM's RoundingMode. flags: inexact, tiny, overflow, snan.
 */
uint32_t __m68k_strict_truncdfsf_round(uint32_t high, uint32_t low,
                                       unsigned mode, unsigned *flags) {
  unsigned sign = high >> 31, exp = (high >> 20) & 2047;
  uint64_t frac = ((uint64_t)(high & 0xfffff) << 32) | low;
  uint32_t s = sign << 31;
  *flags = 0;
  if (exp == 2047) {
    if (!frac)
      return s | 0x7f800000;
    if (!(frac & (1ULL << 51)))
      *flags = 8;
    return s | 0x7fc00000 | (uint32_t)(frac >> 29);
  }
  if (!exp && !frac)
    return s;
  int e = exp ? (int)exp - 1023 : -1022;
  uint64_t mant = frac | (exp ? (1ULL << 52) : 0);
  if (e > 127)
    goto overflow;
  unsigned shift = e < -126 ? (unsigned)(-97 - e) : 29;
  uint64_t q = shift < 64 ? mant >> shift : 0;
  uint64_t rem = shift < 64 ? mant & ((1ULL << shift) - 1) : mant;
  int half = shift < 64 && rem == (1ULL << (shift - 1));
  int greater = shift < 64 && rem > (1ULL << (shift - 1));
  if (rem)
    *flags |= 1;
  if (e < -126)
    *flags |= 2;
  if ((mode == 1 && (greater || (half && (q & 1)))) ||
      (mode == 4 && (greater || half)) || (mode == 2 && !sign && rem) ||
      (mode == 3 && sign && rem))
    ++q;
  if (e >= -126 && q == (1ULL << 24)) {
    q >>= 1;
    ++e;
  }
  if (e > 127)
    goto overflow;
  if (e < -126)
    return s | (uint32_t)q;
  return s | ((uint32_t)(e + 127) << 23) | ((uint32_t)q & 0x7fffff);
overflow:
  *flags = 5;
  if (mode == 1 || mode == 4 || (mode == 2 && !sign) || (mode == 3 && sign))
    return s | 0x7f800000;
  return s | 0x7f7fffff;
}

/* Mode 5 is dynamic; the other values match LLVM's RoundingMode. */
uint32_t __m68k_strict_truncdfsf_word(uint32_t high, uint32_t low,
                                      unsigned mode) {
  if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned flags;
  uint32_t result = __m68k_strict_truncdfsf_round(high, low, mode, &flags);
  if (flags & 8)
    __m68k_strict_raise_snan(high, low);
  else if (flags & 4)
    __m68k_strict_raise_overflow();
  else if (flags & 2) {
    if (flags & 1)
      __m68k_strict_raise_tiny_inexact();
    else
      __m68k_strict_raise_tiny_exact();
  } else if (flags & 1)
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  return result;
}

extern void __m68k_strict_ccsf(uint32_t);
uint32_t __m68k_strict_truncdfsf_raw(uint32_t high, uint32_t low,
                                     uint32_t mode) {
  uint32_t result = __m68k_strict_truncdfsf_word(high, low, mode);
  __m68k_strict_ccsf(result);
  return result;
}
