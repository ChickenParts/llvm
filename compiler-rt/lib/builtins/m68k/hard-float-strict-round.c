//===-- hard-float-strict-round.c - M68k integral rounding bits -----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#include "hard-float-strict-round.h"

// Modes follow llvm::RoundingMode: zero, nearest-even, up, down, nearest-away.
// The result stays in the input format and all operations are integer-only.
uint64_t __m68k_strict_round_bits(uint64_t bits, unsigned width, unsigned mode,
                                  unsigned operation, unsigned *flags) {
  const unsigned fracbits = width == 32 ? 23 : 52;
  const unsigned bias = width == 32 ? 127 : 1023;
  const unsigned expmask = width == 32 ? 255 : 2047;
  const uint64_t fracmask = (UINT64_C(1) << fracbits) - 1;
  const uint64_t signmask = UINT64_C(1) << (width - 1);
  const uint64_t sign = bits & signmask;
  const uint64_t fraction = bits & fracmask;
  const unsigned exponent = (unsigned)((bits >> fracbits) & expmask);
  *flags = M68K_ROUND_EXACT;
  if (exponent == expmask) {
    if (fraction && !(fraction & (UINT64_C(1) << (fracbits - 1)))) {
      *flags = M68K_ROUND_SNAN;
      return bits | (UINT64_C(1) << (fracbits - 1));
    }
    return bits;
  }
  if (!(bits & ~signmask))
    return bits;
  int e = (int)exponent - (int)bias;
  if (e >= (int)fracbits)
    return bits;

  if (operation == M68K_ROUND_CEIL)
    mode = 2;
  else if (operation == M68K_ROUND_FLOOR)
    mode = 3;
  else if (operation == M68K_ROUND_TRUNC)
    mode = 0;
  else if (operation == M68K_ROUND_AWAY)
    mode = 4;
  else if (operation == M68K_ROUND_EVEN)
    mode = 1;

  uint64_t result, remainder;
  int above_half, exactly_half;
  if (e < 0) {
    result = sign;
    remainder = 1; // Value is nonzero.
    above_half = e == -1 && fraction != 0;
    exactly_half = e == -1 && fraction == 0;
  } else {
    const unsigned shift = fracbits - (unsigned)e;
    const uint64_t unit = UINT64_C(1) << shift;
    remainder = bits & (unit - 1);
    if (!remainder)
      return bits;
    result = bits & ~(unit - 1);
    above_half = remainder > (unit >> 1);
    exactly_half = remainder == (unit >> 1);
  }

  if (operation == M68K_ROUND_RINT)
    *flags = M68K_ROUND_INEXACT;
  int increment = (mode == 2 && !sign) || (mode == 3 && sign);
  if (mode == 1 || mode == 4) {
    int odd = e >= 0 && ((result >> (fracbits - (unsigned)e)) & 1);
    increment = above_half || (exactly_half && (mode == 4 || odd));
  }
  if (increment)
    result += e < 0 ? (uint64_t)bias << fracbits
                    : UINT64_C(1) << (fracbits - (unsigned)e);
  return result;
}
