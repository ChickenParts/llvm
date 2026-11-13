//===-- hard-float-strict-add.c - M68k raw-bit addition ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
/* Flags: inexact=1, tiny=2, overflow=4, unsupported-special=8. */
static uint64_t jam(uint64_t x, unsigned n) {
  if (!n)
    return x;
  if (n >= 64)
    return x != 0;
  return (x >> n) | ((x << (64 - n)) != 0);
}
uint64_t __m68k_strict_add_finite_bits(uint64_t a, uint64_t b, unsigned width,
                                       unsigned mode, unsigned subtract,
                                       unsigned *flags) {
  unsigned fb = width == 32 ? 23 : 52;
  unsigned eb = width == 32 ? 8 : 11;
  uint64_t signbit = 1ULL << (width - 1), fracmask = (1ULL << fb) - 1;
  unsigned expmask = (1U << eb) - 1;
  if (subtract)
    b ^= signbit;
  unsigned as = (a & signbit) != 0, bs = (b & signbit) != 0;
  unsigned ae = (a >> fb) & expmask, be = (b >> fb) & expmask;
  uint64_t af = a & fracmask, bf = b & fracmask;
  *flags = 0;
  if (ae == expmask || be == expmask) {
    *flags = 8;
    return 0;
  }
  uint64_t am = (af | (ae ? 1ULL << fb : 0)) << 3;
  uint64_t bm = (bf | (be ? 1ULL << fb : 0)) << 3;
  ae = ae ? ae : 1;
  be = be ? be : 1;
  if (ae < be || (ae == be && am < bm)) {
    unsigned e = ae;
    ae = be;
    be = e;
    uint64_t m = am;
    am = bm;
    bm = m;
    unsigned s = as;
    as = bs;
    bs = s;
  }
  bm = jam(bm, ae - be);
  uint64_t sum;
  if (as == bs) {
    sum = am + bm;
    if (sum & (1ULL << (fb + 4))) {
      sum = jam(sum, 1);
      ++ae;
    }
  } else {
    sum = am - bm;
    if (!sum)
      return mode == 3 ? signbit : 0;
    while (ae > 1 && !(sum & (1ULL << (fb + 3)))) {
      sum <<= 1;
      --ae;
    }
  }
  if (!sum)
    return as ? signbit : 0;
  unsigned rem = sum & 7;
  uint64_t q = sum >> 3;
  if (rem)
    *flags |= 1;
  if (ae == 1 && q < (1ULL << fb))
    *flags |= 2;
  if ((mode == 1 && (rem > 4 || (rem == 4 && (q & 1)))) ||
      (mode == 4 && rem >= 4) || (mode == 2 && !as && rem) ||
      (mode == 3 && as && rem))
    ++q;
  if (q & (1ULL << (fb + 1))) {
    q >>= 1;
    ++ae;
  }
  if (ae >= expmask) {
    *flags = 5;
    int infinity =
        mode == 1 || mode == 4 || (mode == 2 && !as) || (mode == 3 && as);
    return (as ? signbit : 0) |
           (infinity ? (uint64_t)expmask << fb
                     : ((uint64_t)(expmask - 1) << fb) | fracmask);
  }
  unsigned stored_exp = ae == 1 && q < (1ULL << fb) ? 0 : ae;
  return (as ? signbit : 0) | ((uint64_t)stored_exp << fb) | (q & fracmask);
}

extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_raise_tiny_exact(void);
extern void __m68k_strict_raise_tiny_inexact(void);
extern void __m68k_strict_raise_overflow(void);
extern void __m68k_strict_clear_current(void);

/* Mode 5 selects the current FPCR rounding mode. */
static uint64_t add_full(uint64_t a, uint64_t b, unsigned width, unsigned mode,
                         unsigned subtract) {
  unsigned fb = width == 32 ? 23 : 52;
  unsigned eb = width == 32 ? 8 : 11;
  uint64_t signbit = 1ULL << (width - 1);
  uint64_t fracmask = (1ULL << fb) - 1;
  uint64_t expmask = ((1ULL << eb) - 1) << fb;
  uint64_t quietbit = 1ULL << (fb - 1);
  int an = (a & expmask) == expmask && (a & fracmask);
  int bn = (b & expmask) == expmask && (b & fracmask);
  int as = an && !(a & quietbit), bs = bn && !(b & quietbit);
  if (an || bn) {
    uint64_t chosen = as ? a : bs ? b : an ? a : b;
    if (as || bs) {
      if (width == 32) {
        uint32_t words[2];
        __m68k_strict_extsfdf_words((uint32_t)chosen, words);
      } else {
        __m68k_strict_raise_snan((uint32_t)(chosen >> 32), (uint32_t)chosen);
      }
    } else {
      __m68k_strict_clear_current();
    }
    return chosen | quietbit;
  }
  int ai = (a & expmask) == expmask;
  int bi = (b & expmask) == expmask;
  uint64_t effective_b = subtract ? b ^ signbit : b;
  if (ai || bi) {
    if (ai && bi && ((a ^ effective_b) & signbit)) {
      __m68k_strict_raise_invalid();
      return expmask | quietbit;
    }
    __m68k_strict_clear_current();
    return ai ? a : effective_b;
  }
  if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned flags;
  uint64_t result = __m68k_strict_add_finite_bits(a, b, width, mode, subtract,
                                                  &flags);
  if (flags & 4)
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

uint32_t __m68k_strict_addsf_word(uint32_t a, uint32_t b, uint32_t mode,
                                  uint32_t subtract) {
  return (uint32_t)add_full(a, b, 32, mode, subtract);
}
void __m68k_strict_adddf_words(uint32_t ah, uint32_t al, uint32_t bh,
                                uint32_t bl, uint32_t mode, uint32_t subtract,
                                uint32_t out[2]) {
  uint64_t result = add_full(((uint64_t)ah << 32) | al,
                             ((uint64_t)bh << 32) | bl, 64, mode, subtract);
  out[0] = (uint32_t)(result >> 32);
  out[1] = (uint32_t)result;
}

/* FMOVE.D to an FP register observes FPCR precision on this target. Construct
 * an exact extended representation so the FP0 return does not round again. */
void __m68k_strict_adddf_extended(uint32_t ah, uint32_t al, uint32_t bh,
                                   uint32_t bl, uint32_t mode,
                                   uint32_t subtract, uint32_t out[3]) {
  uint32_t words[2];
  __m68k_strict_adddf_words(ah, al, bh, bl, mode, subtract, words);
  uint32_t sign = words[0] & 0x80000000U;
  unsigned exponent = (words[0] >> 20) & 0x7ff;
  uint64_t fraction = ((uint64_t)(words[0] & 0xfffffU) << 32) | words[1];
  uint64_t significand;
  if (exponent == 0x7ff) {
    exponent = 0x7fff;
    significand = (1ULL << 63) | (fraction << 11);
  } else if (exponent == 0 && !fraction) {
    significand = 0;
  } else {
    int unbiased = exponent ? (int)exponent - 1023 : -1022;
    significand = fraction | (exponent ? 1ULL << 52 : 0);
    while (!(significand & (1ULL << 52))) {
      significand <<= 1;
      --unbiased;
    }
    exponent = (unsigned)(unbiased + 16383);
    significand <<= 11;
  }
  out[0] = sign | (exponent << 16);
  out[1] = (uint32_t)(significand >> 32);
  out[2] = (uint32_t)significand;
}

/* The raw-result entry point updates condition codes without an intervening FP
 * transfer, so a later strict operation can consume exactly the same bits. */
uint32_t __m68k_strict_addsf_raw(uint32_t a, uint32_t b, uint32_t mode,
                                 uint32_t subtract) {
  uint32_t result = __m68k_strict_addsf_word(a, b, mode, subtract);
  uint32_t cc = (result & 0x80000000U) ? 0x08000000U : 0;
  uint32_t magnitude = result & 0x7fffffffU;
  if (!magnitude)
    cc |= 0x04000000U;
  else if ((magnitude & 0x7f800000U) == 0x7f800000U)
    cc |= (magnitude & 0x007fffffU) ? 0x01000000U : 0x02000000U;
  uint32_t fpsr;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  fpsr = (fpsr & 0xf0ffffffU) | cc;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(fpsr) : "memory");
  return result;
}
