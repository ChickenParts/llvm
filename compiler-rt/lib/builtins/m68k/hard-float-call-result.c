//===-- hard-float-call-result.c - Decode raw FP0 call results ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

// All operations are integer-only. In particular, decoding must not clear
// the current exception byte or consume a signaling NaN returned in FP0.
static uint64_t round_right(uint64_t value, unsigned shift, unsigned mode,
                            unsigned negative) {
  if (!shift)
    return value;
  uint64_t q, remainder;
  unsigned above_half, at_half;
  if (shift < 64) {
    q = value >> shift;
    remainder = value & ((UINT64_C(1) << shift) - 1);
    uint64_t half = UINT64_C(1) << (shift - 1);
    above_half = remainder > half;
    at_half = remainder == half;
  } else {
    q = 0;
    remainder = value;
    above_half = shift == 64 && value > (UINT64_C(1) << 63);
    at_half = shift == 64 && value == (UINT64_C(1) << 63);
  }
  unsigned increment =
      (mode == 0 && (above_half || (at_half && (q & 1)))) ||
      (mode == 2 && negative && remainder) ||
      (mode == 3 && !negative && remainder);
  return q + increment;
}

static uint64_t overflow(uint64_t sign, unsigned negative, unsigned mode,
                         unsigned fraction_bits, unsigned max_exponent) {
  unsigned infinity = mode == 0 || (mode == 2 && negative) ||
                      (mode == 3 && !negative);
  return sign | (((uint64_t)max_exponent << fraction_bits) - !infinity);
}

static uint64_t decode(uint32_t sign_exponent, uint32_t high, uint32_t low,
                        uint32_t fpcr, unsigned fraction_bits,
                        unsigned exponent_bits) {
  unsigned negative = sign_exponent >> 31;
  uint64_t sign = (uint64_t)negative << (fraction_bits + exponent_bits);
  unsigned exponent = (sign_exponent >> 16) & 0x7fff;
  uint64_t significand = ((uint64_t)high << 32) | low;
  unsigned max_exponent = (1U << exponent_bits) - 1;
  unsigned bias = max_exponent / 2;
  unsigned mode = (fpcr >> 4) & 3;
  uint64_t fraction_mask = (UINT64_C(1) << fraction_bits) - 1;

  if (exponent == 0x7fff) {
    uint64_t payload = significand & ~(UINT64_C(1) << 63);
    uint64_t fraction = payload >> (63 - fraction_bits);
    // Keep a low-only NaN payload nonzero, without inventing the quiet bit.
    if (payload && !fraction)
      fraction = 1;
    return sign | ((uint64_t)max_exponent << fraction_bits) | fraction;
  }
  if (!significand)
    return sign;

  int unbiased = exponent ? (int)exponent - 16383 : -16382;
  while (!(significand & (UINT64_C(1) << 63))) {
    significand <<= 1;
    --unbiased;
  }
  int target_exponent = unbiased + (int)bias;
  if (target_exponent >= (int)max_exponent)
    return overflow(sign, negative, mode, fraction_bits, max_exponent);
  if (target_exponent <= 0) {
    unsigned shift = 63 - fraction_bits + (unsigned)(1 - target_exponent);
    // A carry from the subnormal significand naturally encodes min-normal.
    return sign | round_right(significand, shift, mode, negative);
  }

  uint64_t q = round_right(significand, 63 - fraction_bits, mode, negative);
  if (q == (UINT64_C(1) << (fraction_bits + 1))) {
    q >>= 1;
    ++target_exponent;
  }
  if (target_exponent >= (int)max_exponent)
    return overflow(sign, negative, mode, fraction_bits, max_exponent);
  return sign | ((uint64_t)target_exponent << fraction_bits) |
         (q & fraction_mask);
}

uint32_t __m68k_fp80_to_sf_bits(uint32_t exponent, uint32_t high, uint32_t low,
                               uint32_t fpcr) {
  return (uint32_t)decode(exponent, high, low, fpcr, 23, 8);
}

uint64_t __m68k_fp80_to_df_bits(uint32_t exponent, uint32_t high, uint32_t low,
                               uint32_t fpcr) {
  return decode(exponent, high, low, fpcr, 52, 11);
}
