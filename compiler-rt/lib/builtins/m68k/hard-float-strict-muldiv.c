//===-- hard-float-strict-muldiv.c - M68k integer mul/div ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
typedef struct {
  uint64_t hi, lo;
} U128;
static U128 mul64(uint64_t a, uint64_t b) {
  uint64_t p0 = (uint64_t)(uint32_t)a * (uint32_t)b;
  uint64_t p1 = (a >> 32) * (uint32_t)b, p2 = (uint64_t)(uint32_t)a * (b >> 32);
  uint64_t p3 = (a >> 32) * (b >> 32);
  uint64_t mid = (p0 >> 32) + (uint32_t)p1 + (uint32_t)p2;
  U128 r = {p3 + (p1 >> 32) + (p2 >> 32) + (mid >> 32),
            (p0 & 0xffffffffULL) | (mid << 32)};
  return r;
}
static unsigned bit128(U128 x, unsigned n) {
  if (n >= 128)
    return 0;
  return n >= 64 ? (unsigned)((x.hi >> (n - 64)) & 1)
                 : (unsigned)((x.lo >> n) & 1);
}
static int low128(U128 x, unsigned n) {
  if (!n)
    return 0;
  if (n >= 128)
    return x.hi || x.lo;
  if (n >= 64)
    return x.lo || (n > 64 && (x.hi & ((1ULL << (n - 64)) - 1)));
  return (x.lo & ((1ULL << n) - 1)) != 0;
}
static uint64_t shr128(U128 x, unsigned n) {
  if (n >= 128)
    return 0;
  if (n >= 64)
    return x.hi >> (n - 64);
  if (!n)
    return x.lo;
  return (x.lo >> n) | (x.hi << (64 - n));
}
/* Flags: inexact=1, tiny=2, overflow=4, unsupported special=8. */
uint64_t __m68k_strict_muldiv_finite_bits(uint64_t a, uint64_t b,
                                          unsigned width, unsigned mode,
                                          unsigned divide, unsigned *flags) {
  unsigned fb = width == 32 ? 23 : 52, eb = width == 32 ? 8 : 11,
           bias = width == 32 ? 127 : 1023;
  unsigned maxexp = (1U << eb) - 1;
  uint64_t signbit = 1ULL << (width - 1), mask = (1ULL << fb) - 1;
  unsigned sign = ((a ^ b) & signbit) != 0, ax = (a >> fb) & maxexp,
           bx = (b >> fb) & maxexp;
  uint64_t am = a & mask, bm = b & mask;
  *flags = 0;
  if (ax == maxexp || bx == maxexp || (!ax && !am) || (!bx && !bm)) {
    *flags = 8;
    return 0;
  }
  int ae = ax ? (int)ax - (int)bias : 1 - (int)bias;
  int be = bx ? (int)bx - (int)bias : 1 - (int)bias;
  if (ax)
    am |= 1ULL << fb;
  if (bx)
    bm |= 1ULL << fb;
  while (!(am & (1ULL << fb))) {
    am <<= 1;
    --ae;
  }
  while (!(bm & (1ULL << fb))) {
    bm <<= 1;
    --be;
  }
  int e, emin = 1 - (int)bias, emax = (int)bias;
  uint64_t q;
  int inexact, greater, half;
  if (!divide) {
    U128 product = mul64(am, bm);
    e = ae + be + (int)bit128(product, 2 * fb + 1);
    int n = (e < emin ? emin : e) + (int)fb - ae - be;
    q = shr128(product, (unsigned)n);
    unsigned guard = bit128(product, (unsigned)(n - 1));
    int sticky = low128(product, (unsigned)(n - 1));
    inexact = guard || sticky;
    greater = guard && sticky;
    half = guard && !sticky;
  } else {
    e = ae - be - (am < bm);
    int n = ae - be - ((e < emin ? emin : e) - (int)fb);
    if (n < 0) {
      q = 0;
      inexact = 1;
      greater = n == -1 && am > bm;
      half = n == -1 && am == bm;
    } else {
      uint64_t rem = am;
      q = rem >= bm;
      if (q)
        rem -= bm;
      for (int i = 0; i < n; ++i) {
        rem <<= 1;
        q <<= 1;
        if (rem >= bm) {
          rem -= bm;
          q |= 1;
        }
      }
      inexact = rem != 0;
      greater = rem > bm - rem;
      half = rem == bm - rem;
    }
  }
  if (inexact)
    *flags |= 1;
  if (e < emin)
    *flags |= 2;
  if ((mode == 1 && (greater || (half && (q & 1)))) ||
      (mode == 4 && (greater || half)) || (mode == 2 && !sign && inexact) ||
      (mode == 3 && sign && inexact))
    ++q;
  if (e >= emin && q == (1ULL << (fb + 1))) {
    q >>= 1;
    ++e;
  }
  if (e > emax) {
    *flags = 5;
    int inf =
        mode == 1 || mode == 4 || (mode == 2 && !sign) || (mode == 3 && sign);
    return (sign ? signbit : 0) | (inf ? (uint64_t)maxexp << fb
                                       : ((uint64_t)(maxexp - 1) << fb) | mask);
  }
  unsigned out_exp =
      e < emin ? (q >= (1ULL << fb) ? 1 : 0) : (unsigned)(e + (int)bias);
  return (sign ? signbit : 0) | ((uint64_t)out_exp << fb) | (q & mask);
}

extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_divzero(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_raise_tiny_exact(void);
extern void __m68k_strict_raise_tiny_inexact(void);
extern void __m68k_strict_raise_overflow(void);
extern void __m68k_strict_clear_current(void);
extern void __m68k_fp64_to_extended(uint32_t, uint32_t, uint32_t[3]);

static uint64_t muldiv_full(uint64_t a, uint64_t b, unsigned width,
                            unsigned mode, unsigned divide) {
  unsigned fb = width == 32 ? 23 : 52;
  unsigned eb = width == 32 ? 8 : 11;
  uint64_t signbit = 1ULL << (width - 1);
  uint64_t fracmask = (1ULL << fb) - 1;
  uint64_t expmask = ((1ULL << eb) - 1) << fb;
  uint64_t quietbit = 1ULL << (fb - 1);
  uint64_t sign = (a ^ b) & signbit;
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
  int ai = (a & expmask) == expmask, bi = (b & expmask) == expmask;
  int az = !(a & ~signbit), bz = !(b & ~signbit);
  if ((divide && ((az && bz) || (ai && bi))) ||
      (!divide && ((az && bi) || (ai && bz)))) {
    __m68k_strict_raise_invalid();
    return expmask | quietbit;
  }
  if (divide && bz && !ai) {
    __m68k_strict_raise_divzero();
    return sign | expmask;
  }
  if (ai || (!divide && bi)) {
    __m68k_strict_clear_current();
    return sign | expmask;
  }
  if (az || (divide && bi) || (!divide && bz)) {
    __m68k_strict_clear_current();
    return sign;
  }
  if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned flags;
  uint64_t result =
      __m68k_strict_muldiv_finite_bits(a, b, width, mode, divide, &flags);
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
uint32_t __m68k_strict_muldivsf_word(uint32_t a, uint32_t b, uint32_t mode,
                                     uint32_t divide) {
  return (uint32_t)muldiv_full(a, b, 32, mode, divide);
}
void __m68k_strict_muldivdf_extended(uint32_t ah, uint32_t al, uint32_t bh,
                                     uint32_t bl, uint32_t mode,
                                     uint32_t divide, uint32_t out[3]) {
  uint64_t result = muldiv_full(((uint64_t)ah << 32) | al,
                                ((uint64_t)bh << 32) | bl, 64, mode, divide);
  __m68k_fp64_to_extended((uint32_t)(result >> 32), (uint32_t)result, out);
}

extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);
uint32_t __m68k_strict_muldivsf_raw(uint32_t a, uint32_t b, uint32_t mode,
                                    uint32_t divide) {
  uint32_t result = __m68k_strict_muldivsf_word(a, b, mode, divide);
  __m68k_strict_ccsf(result);
  return result;
}
uint64_t __m68k_strict_muldivdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                    uint32_t bl, uint32_t mode,
                                    uint32_t divide) {
  uint64_t result = muldiv_full(((uint64_t)ah << 32) | al,
                                ((uint64_t)bh << 32) | bl, 64, mode, divide);
  __m68k_strict_ccdf(result);
  return result;
}
