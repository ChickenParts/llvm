//===-- hard-float-int64.c - M68k integer conversion kernels --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-int64.h"

typedef struct {
  unsigned fraction_bits;
  unsigned exponent_bits;
  unsigned bias;
} FPFormat;

static FPFormat format_for_width(unsigned width) {
  FPFormat format;
  if (width == 32) {
    format.fraction_bits = 23;
    format.exponent_bits = 8;
    format.bias = 127;
  } else {
    format.fraction_bits = 52;
    format.exponent_bits = 11;
    format.bias = 1023;
  }
  return format;
}

static unsigned bit_length(uint64_t value) {
  unsigned length = 0;
  while (value) {
    ++length;
    value >>= 1;
  }
  return length;
}

static unsigned should_increment(unsigned mode, unsigned negative,
                                 uint64_t significand, uint64_t remainder,
                                 unsigned shift) {
  uint64_t halfway = UINT64_C(1) << (shift - 1);
  switch (mode) {
  case 1: // nearest, ties to even
    return remainder > halfway ||
           (remainder == halfway && (significand & 1));
  case 2: // toward positive infinity
    return !negative;
  case 3: // toward negative infinity
    return negative;
  case 4: // nearest, ties away from zero
    return remainder >= halfway;
  case 0: // toward zero
  default:
    return 0;
  }
}

uint64_t __m68k_i64_to_fp_bits(uint64_t value, unsigned width, unsigned mode,
                               unsigned is_signed, unsigned *inexact) {
  FPFormat format = format_for_width(width);
  unsigned precision = format.fraction_bits + 1;
  unsigned negative = is_signed && (unsigned)(value >> 63);
  uint64_t magnitude = negative ? UINT64_C(0) - value : value;
  unsigned discarded = 0;
  uint64_t result = 0;

  if (magnitude) {
    unsigned length = bit_length(magnitude);
    unsigned shift = length > precision ? length - precision : 0;
    uint64_t significand;

    if (shift) {
      uint64_t mask = (UINT64_C(1) << shift) - 1;
      uint64_t remainder = magnitude & mask;
      significand = magnitude >> shift;
      discarded = remainder != 0;
      if (discarded &&
          should_increment(mode, negative, significand, remainder, shift)) {
        ++significand;
        if (significand == (UINT64_C(1) << precision)) {
          significand >>= 1;
          ++length;
        }
      }
    } else {
      significand = magnitude << (precision - length);
    }

    uint64_t sign = (uint64_t)negative << (width - 1);
    uint64_t exponent = (uint64_t)(length - 1 + format.bias)
                        << format.fraction_bits;
    uint64_t fraction_mask =
        (UINT64_C(1) << format.fraction_bits) - UINT64_C(1);
    result = sign | exponent | (significand & fraction_mask);
  }

  if (inexact)
    *inexact = discarded;
  return result;
}

static uint64_t invalid(unsigned *flags) {
  if (flags)
    *flags = M68K_I64_INVALID;
  return 0;
}

uint64_t __m68k_fp_to_i64_bits(uint64_t bits, unsigned width,
                               unsigned is_unsigned, unsigned *flags) {
  FPFormat format = format_for_width(width);
  uint64_t raw = width == 32 ? (uint32_t)bits : bits;
  unsigned total_width = width;
  uint64_t sign_mask = UINT64_C(1) << (total_width - 1);
  unsigned negative = (raw & sign_mask) != 0;
  uint64_t fraction_mask =
      (UINT64_C(1) << format.fraction_bits) - UINT64_C(1);
  unsigned exponent_mask = (1U << format.exponent_bits) - 1;
  unsigned exponent = (unsigned)(raw >> format.fraction_bits) & exponent_mask;
  uint64_t fraction = raw & fraction_mask;
  uint64_t exponent_max = exponent_mask;
  uint64_t result = 0;

  if (exponent == exponent_max) {
    if (fraction && !(fraction & (UINT64_C(1) << (format.fraction_bits - 1)))) {
      if (flags)
        *flags = M68K_I64_SNAN;
      return 0;
    }
    return invalid(flags);
  }

  if (exponent == 0) {
    if (flags)
      *flags = fraction ? M68K_I64_INEXACT : M68K_I64_EXACT;
    return 0;
  }

  int unbiased_exponent = (int)exponent - (int)format.bias;
  if (unbiased_exponent < 0) {
    if (flags)
      *flags = M68K_I64_INEXACT;
    return 0;
  }

  if (is_unsigned && negative)
    return invalid(flags);
  if (unbiased_exponent > 63)
    return invalid(flags);

  uint64_t significand = (UINT64_C(1) << format.fraction_bits) | fraction;
  if (unbiased_exponent == 63) {
    if (!is_unsigned) {
      if (!negative || fraction)
        return invalid(flags);
      result = UINT64_C(1) << 63;
    } else {
      result = significand << (63 - format.fraction_bits);
    }
  } else if ((unsigned)unbiased_exponent >= format.fraction_bits) {
    result = significand << ((unsigned)unbiased_exponent -
                             format.fraction_bits);
  } else {
    unsigned shift = format.fraction_bits - (unsigned)unbiased_exponent;
    uint64_t remainder_mask = (UINT64_C(1) << shift) - UINT64_C(1);
    result = significand >> shift;
    if (flags)
      *flags = (significand & remainder_mask) ? M68K_I64_INEXACT
                                              : M68K_I64_EXACT;
    if (negative)
      result = UINT64_C(0) - result;
    return result;
  }

  if (negative)
    result = UINT64_C(0) - result;
  if (flags)
    *flags = M68K_I64_EXACT;
  return result;
}
