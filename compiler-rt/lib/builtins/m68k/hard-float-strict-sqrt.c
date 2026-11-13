//===-- hard-float-strict-sqrt.c - M68k integer square root -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
/* Result flags: inexact=1, unsupported input=8. */
static unsigned bit_at(uint64_t m, unsigned position, unsigned shift) {
  if (position < shift || position - shift >= 64)
    return 0;
  return (unsigned)((m >> (position - shift)) & 1);
}
uint64_t __m68k_strict_sqrt_finite_bits(uint64_t bits, unsigned width,
                                        unsigned mode, unsigned *flags) {
  unsigned fb = width == 32 ? 23 : 52, eb = width == 32 ? 8 : 11,
           bias = width == 32 ? 127 : 1023;
  uint64_t signbit = 1ULL << (width - 1), fracmask = (1ULL << fb) - 1;
  unsigned exp = (bits >> fb) & ((1U << eb) - 1);
  uint64_t mant = bits & fracmask;
  *flags = 0;
  if (exp == ((1U << eb) - 1) || ((bits & signbit) && (exp || mant))) {
    *flags = 8;
    return 0;
  }
  if (!exp && !mant)
    return bits;
  int e = exp ? (int)exp - (int)bias : 1 - (int)bias;
  if (exp)
    mant |= 1ULL << fb;
  while (!(mant & (1ULL << fb))) {
    mant <<= 1;
    --e;
  }
  unsigned odd = (e % 2) != 0;
  int result_e = e / 2 - (e < 0 && odd);
  unsigned shift = fb + odd;
  uint64_t root = 0, rem = 0;
  for (int i = (int)fb; i >= 0; --i) {
    unsigned pos = (unsigned)i * 2;
    rem = (rem << 2) | (bit_at(mant, pos + 1, shift) << 1) |
          bit_at(mant, pos, shift);
    uint64_t trial = (root << 2) | 1;
    root <<= 1;
    if (rem >= trial) {
      rem -= trial;
      root |= 1;
    }
  }
  if (rem)
    *flags = 1;
  if (((mode == 1 || mode == 4) && rem > root) || (mode == 2 && rem))
    ++root;
  if (root == (1ULL << (fb + 1))) {
    root >>= 1;
    ++result_e;
  }
  return ((uint64_t)(result_e + (int)bias) << fb) | (root & fracmask);
}

extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_clear_current(void);
extern void __m68k_fp64_to_extended(uint32_t, uint32_t, uint32_t[3]);

static uint64_t sqrt_full(uint64_t bits, unsigned width, unsigned mode) {
  unsigned fb = width == 32 ? 23 : 52;
  unsigned eb = width == 32 ? 8 : 11;
  uint64_t signbit = 1ULL << (width - 1);
  uint64_t fracmask = (1ULL << fb) - 1;
  uint64_t expmask = ((1ULL << eb) - 1) << fb;
  uint64_t quietbit = 1ULL << (fb - 1);
  if ((bits & expmask) == expmask && (bits & fracmask)) {
    if (!(bits & quietbit)) {
      if (width == 32) {
        uint32_t words[2];
        __m68k_strict_extsfdf_words((uint32_t)bits, words);
      } else {
        __m68k_strict_raise_snan((uint32_t)(bits >> 32), (uint32_t)bits);
      }
    } else {
      __m68k_strict_clear_current();
    }
    return bits | quietbit;
  }
  if ((bits & signbit) && (bits & ~signbit)) {
    __m68k_strict_raise_invalid();
    return expmask | quietbit;
  }
  if ((bits & expmask) == expmask || !(bits & ~signbit)) {
    __m68k_strict_clear_current();
    return bits;
  }
  if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned flags;
  uint64_t result = __m68k_strict_sqrt_finite_bits(bits, width, mode, &flags);
  if (flags & 1)
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  return result;
}
uint32_t __m68k_strict_sqrtsf_word(uint32_t bits, uint32_t mode) {
  return (uint32_t)sqrt_full(bits, 32, mode);
}
void __m68k_strict_sqrtdf_extended(uint32_t high, uint32_t low, uint32_t mode,
                                   uint32_t out[3]) {
  uint64_t result = sqrt_full(((uint64_t)high << 32) | low, 64, mode);
  __m68k_fp64_to_extended((uint32_t)(result >> 32), (uint32_t)result, out);
}

extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);
uint32_t __m68k_strict_sqrtsf_raw(uint32_t bits, uint32_t mode) {
  uint32_t result = __m68k_strict_sqrtsf_word(bits, mode);
  __m68k_strict_ccsf(result);
  return result;
}
uint64_t __m68k_strict_sqrtdf_raw(uint32_t high, uint32_t low, uint32_t mode) {
  uint64_t result = sqrt_full(((uint64_t)high << 32) | low, 64, mode);
  __m68k_strict_ccdf(result);
  return result;
}
