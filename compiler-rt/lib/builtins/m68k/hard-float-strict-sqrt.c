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
