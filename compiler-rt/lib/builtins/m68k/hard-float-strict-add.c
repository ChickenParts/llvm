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
