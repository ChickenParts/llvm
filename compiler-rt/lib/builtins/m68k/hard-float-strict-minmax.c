//===-- hard-float-strict-minmax.c - IEEE 754-2008 minNum/maxNum ----------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#include "hard-float-strict-minmax.h"

uint64_t __m68k_strict_minmax_ieee_bits(uint64_t a, uint64_t b, unsigned width,
                                        unsigned op, unsigned *invalid) {
  const unsigned max = op & 1;
  const int propagate_nan = (op & 2) != 0;
  const uint64_t sign = UINT64_C(1) << (width - 1);
  const unsigned fraction_bits = width == 32 ? 23 : 52;
  const uint64_t fraction = (UINT64_C(1) << fraction_bits) - 1;
  const uint64_t exponent = (sign - 1) & ~fraction;
  const uint64_t quiet = UINT64_C(1) << (fraction_bits - 1);
  const int anan = (a & exponent) == exponent && (a & fraction);
  const int bnan = (b & exponent) == exponent && (b & fraction);
  const int asnan = anan && !(a & quiet);
  const int bsnan = bnan && !(b & quiet);
  *invalid = asnan || bsnan;
  if (*invalid)
    return (asnan ? a : b) | quiet;
  if (anan)
    return (propagate_nan || bnan) ? a : b;
  if (bnan)
    return propagate_nan ? b : a;
  if ((a & ~sign) == 0 && (b & ~sign) == 0)
    return max ? (a & b) : (a | b);
  if ((a ^ b) & sign)
    return ((a & sign) != 0) != (max != 0) ? a : b;
  return ((a < b) != ((a & sign) != 0)) != (max != 0) ? a : b;
}

uint64_t __m68k_strict_minmax_bits(uint64_t a, uint64_t b, unsigned width,
                                   unsigned max, unsigned *invalid) {
  return __m68k_strict_minmax_ieee_bits(a, b, width, max != 0, invalid);
}
