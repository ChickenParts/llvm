//===-- hard-float-strict-convert.c - Raw-bit strict conversions ----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_clear_current(void);

static uint32_t convert(uint32_t high, uint32_t low, int is_unsigned) {
  const uint32_t sign = high >> 31;
  const uint32_t exponent = (high >> 20) & 0x7ff;
  const uint32_t fraction_high = high & 0xfffff;
  if (exponent == 0x7ff) {
    if ((fraction_high || low) && !(fraction_high & 0x80000))
      __m68k_strict_raise_snan(high, low);
    else
      __m68k_strict_raise_invalid();
    return 0;
  }
  if (exponent == 0 && !fraction_high && !low) {
    __m68k_strict_clear_current();
    return 0;
  }
  const int e = (int)exponent - 1023;
  if (e < 0) {
    __m68k_strict_raise_inexact();
    return 0;
  }
  if (e > 31) {
    __m68k_strict_raise_invalid();
    return 0;
  }
  uint64_t significand = ((uint64_t)(fraction_high | 0x100000) << 32) | low;
  unsigned shift = 52U - (unsigned)e;
  uint64_t magnitude = significand >> shift;
  if ((is_unsigned && ((sign && magnitude) || magnitude > 0xffffffffULL)) ||
      (!is_unsigned && magnitude > (sign ? 0x80000000ULL : 0x7fffffffULL))) {
    __m68k_strict_raise_invalid();
    return 0;
  }
  if (significand & ((1ULL << shift) - 1))
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  uint32_t result = (uint32_t)magnitude;
  return sign ? 0U - result : result;
}

uint32_t __m68k_strict_fixdfsi_bits(uint32_t high, uint32_t low) {
  return convert(high, low, 0);
}
uint32_t __m68k_strict_fixunsdfsi_bits(uint32_t high, uint32_t low) {
  return convert(high, low, 1);
}

// Widen the bit pattern exactly without executing an FP instruction. In
// particular, keep the signaling/quiet bit and payload of a NaN intact.
static void widen_float(uint32_t bits, uint32_t out[2]) {
  uint32_t sign = bits & 0x80000000U;
  int exponent = (bits >> 23) & 0xff;
  uint32_t fraction = bits & 0x7fffffU;
  if (exponent == 0xff) {
    out[0] = sign | 0x7ff00000U | (fraction >> 3);
    out[1] = fraction << 29;
    return;
  }
  if (exponent == 0) {
    if (!fraction) {
      out[0] = sign;
      out[1] = 0;
      return;
    }
    exponent = 1;
    while (!(fraction & 0x800000U)) {
      fraction <<= 1;
      --exponent;
    }
    fraction &= 0x7fffffU;
  }
  out[0] = sign | ((uint32_t)(exponent + 896) << 20) | (fraction >> 3);
  out[1] = fraction << 29;
}

static uint32_t convert_float(uint32_t bits, int is_unsigned) {
  uint32_t out[2];
  widen_float(bits, out);
  return convert(out[0], out[1], is_unsigned);
}

uint32_t __m68k_strict_fixsfsi_bits(uint32_t bits) {
  return convert_float(bits, 0);
}
uint32_t __m68k_strict_fixunssfsi_bits(uint32_t bits) {
  return convert_float(bits, 1);
}

void __m68k_strict_extsfdf_words(uint32_t bits, uint32_t out[2]) {
  widen_float(bits, out);
  if ((bits & 0x7f800000U) == 0x7f800000U && (bits & 0x007fffffU) &&
      !(bits & 0x00400000U)) {
    uint32_t high = out[0], low = out[1];
    out[0] |= 0x00080000U; // Quiet the widened NaN result.
    __m68k_strict_raise_snan(high, low);
  } else {
    __m68k_strict_clear_current();
  }
}

/* Return one of less, equal, greater or unordered as bits 1, 2, 4 or 8.
 * Inspect NaNs before any floating transfer can quiet a signaling input. */
uint32_t __m68k_strict_cmpdf_bits(uint32_t ah, uint32_t al, uint32_t bh,
                                  uint32_t bl, uint32_t signaling) {
  uint32_t ae = ah & 0x7ff00000U, be = bh & 0x7ff00000U;
  int an = ae == 0x7ff00000U && ((ah & 0xfffffU) || al);
  int bn = be == 0x7ff00000U && ((bh & 0xfffffU) || bl);
  int as = an && !(ah & 0x80000U), bs = bn && !(bh & 0x80000U);
  uint32_t result;
  if (an || bn) {
    if (as || bs)
      __m68k_strict_raise_snan(as ? ah : bh, as ? al : bl);
    else if (signaling)
      __m68k_strict_raise_invalid();
    else
      __m68k_strict_clear_current();
    result = 8;
  } else {
    __m68k_strict_clear_current();
    uint32_t am = ah & 0x7fffffffU, bm = bh & 0x7fffffffU;
    if ((!am && !al && !bm && !bl) || (ah == bh && al == bl)) {
      result = 2;
    } else if ((ah ^ bh) & 0x80000000U) {
      result = (ah & 0x80000000U) ? 1 : 4;
    } else {
      int magnitude_less = am < bm || (am == bm && al < bl);
      int less = (ah & 0x80000000U) ? !magnitude_less : magnitude_less;
      result = less ? 1 : 4;
    }
  }
  uint32_t fpsr;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  fpsr = (fpsr & 0xf0ffffffU) |
         (result == 1 ? 0x08000000U
          : result == 2 ? 0x04000000U
          : result == 8 ? 0x01000000U
                        : 0);
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(fpsr) : "memory");
  return result;
}

uint32_t __m68k_strict_cmpsf_bits(uint32_t a, uint32_t b,
                                  uint32_t signaling) {
  uint32_t aw[2], bw[2];
  widen_float(a, aw);
  widen_float(b, bw);
  return __m68k_strict_cmpdf_bits(aw[0], aw[1], bw[0], bw[1], signaling);
}

/* A raw-result helper must leave the same result condition codes as the FP0
 * return path, while preserving the exception and quotient fields. */
void __m68k_strict_ccsf(uint32_t bits) {
  uint32_t cc = (bits & 0x80000000U) ? 0x08000000U : 0;
  uint32_t magnitude = bits & 0x7fffffffU;
  if (!magnitude)
    cc |= 0x04000000U;
  else if ((magnitude & 0x7f800000U) == 0x7f800000U)
    cc |= (magnitude & 0x007fffffU) ? 0x01000000U : 0x02000000U;
  uint32_t fpsr;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  fpsr = (fpsr & 0xf0ffffffU) | cc;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(fpsr) : "memory");
}
void __m68k_strict_ccdf(uint64_t bits) {
  uint32_t high = (uint32_t)(bits >> 32), low = (uint32_t)bits;
  uint32_t cc = (high & 0x80000000U) ? 0x08000000U : 0;
  uint32_t magnitude = high & 0x7fffffffU;
  if (!magnitude && !low)
    cc |= 0x04000000U;
  else if ((magnitude & 0x7ff00000U) == 0x7ff00000U)
    cc |= ((magnitude & 0xfffffU) || low) ? 0x01000000U : 0x02000000U;
  uint32_t fpsr;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  fpsr = (fpsr & 0xf0ffffffU) | cc;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(fpsr) : "memory");
}
uint64_t __m68k_strict_extsfdf_raw(uint32_t bits) {
  uint32_t out[2];
  __m68k_strict_extsfdf_words(bits, out);
  uint64_t result = ((uint64_t)out[0] << 32) | out[1];
  __m68k_strict_ccdf(result);
  return result;
}
