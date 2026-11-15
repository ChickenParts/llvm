//===-- hard-float-strict-rem.c - M68k integer remainder kernel ----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-strict-rem.h"

typedef struct {
  unsigned width;
  unsigned fraction_bits;
  unsigned exponent_bits;
  unsigned bias;
  uint64_t sign_mask;
  uint64_t fraction_mask;
  uint64_t exponent_field_mask;
  uint64_t exponent_mask;
  uint64_t quiet_bit;
  uint64_t canonical_nan;
  int minimum_exponent;
} FPFormat;

static FPFormat format_for_width(unsigned width) {
  FPFormat format;
  format.width = width;
  if (width == 32) {
    format.fraction_bits = 23;
    format.exponent_bits = 8;
    format.bias = 127;
  } else {
    format.fraction_bits = 52;
    format.exponent_bits = 11;
    format.bias = 1023;
  }
  format.sign_mask = UINT64_C(1) << (width - 1);
  format.fraction_mask =
      (UINT64_C(1) << format.fraction_bits) - UINT64_C(1);
  format.exponent_field_mask =
      (UINT64_C(1) << format.exponent_bits) - UINT64_C(1);
  format.exponent_mask = format.exponent_field_mask << format.fraction_bits;
  format.quiet_bit = UINT64_C(1) << (format.fraction_bits - 1);
  format.canonical_nan = format.exponent_mask | format.quiet_bit;
  format.minimum_exponent = 1 - (int)format.bias;
  return format;
}

static unsigned exponent_field(uint64_t bits, const FPFormat *format) {
  return (unsigned)((bits >> format->fraction_bits) &
                    format->exponent_field_mask);
}

static int is_nan(uint64_t bits, const FPFormat *format) {
  return (bits & format->exponent_mask) == format->exponent_mask &&
         (bits & format->fraction_mask) != 0;
}

static int is_signaling_nan(uint64_t bits, const FPFormat *format) {
  return is_nan(bits, format) && !(bits & format->quiet_bit);
}

static unsigned bit_length(uint64_t value) {
  unsigned length = 0;
  while (value) {
    ++length;
    value >>= 1;
  }
  return length;
}

static void normalize_finite(uint64_t bits, const FPFormat *format,
                             uint64_t *significand, int *exponent) {
  unsigned field = exponent_field(bits, format);
  uint64_t fraction = bits & format->fraction_mask;
  if (field) {
    *significand = (UINT64_C(1) << format->fraction_bits) | fraction;
    *exponent = (int)field - (int)format->bias;
    return;
  }

  *significand = fraction;
  *exponent = format->minimum_exponent;
  while (!(*significand & (UINT64_C(1) << format->fraction_bits))) {
    *significand <<= 1;
    --*exponent;
  }
}

uint64_t __m68k_strict_rem_bits(uint64_t a, uint64_t b, unsigned width,
                                unsigned *flags) {
  FPFormat format = format_for_width(width);
  uint64_t width_mask = width == 32 ? UINT32_MAX : UINT64_MAX;
  a &= width_mask;
  b &= width_mask;

  if (flags)
    *flags = M68K_STRICT_REM_EXACT;

  int a_nan = is_nan(a, &format);
  int b_nan = is_nan(b, &format);
  if (a_nan || b_nan) {
    int a_snan = is_signaling_nan(a, &format);
    int b_snan = is_signaling_nan(b, &format);
    uint64_t chosen = a_snan ? a : b_snan ? b : a_nan ? a : b;
    if (flags && (a_snan || b_snan))
      *flags = M68K_STRICT_REM_SNAN;
    return (chosen | format.quiet_bit) & width_mask;
  }

  unsigned a_exp = exponent_field(a, &format);
  unsigned b_exp = exponent_field(b, &format);
  int a_infinite = a_exp == format.exponent_field_mask;
  int b_infinite = b_exp == format.exponent_field_mask;
  uint64_t a_magnitude = a & ~format.sign_mask;
  uint64_t b_magnitude = b & ~format.sign_mask;
  int a_zero = a_magnitude == 0;
  int b_zero = b_magnitude == 0;

  if (a_infinite || b_zero) {
    if (flags)
      *flags = M68K_STRICT_REM_INVALID;
    return format.canonical_nan;
  }
  if (b_infinite || a_zero)
    return a;

  uint64_t a_significand, b_significand;
  int a_exponent, b_exponent;
  normalize_finite(a, &format, &a_significand, &a_exponent);
  normalize_finite(b, &format, &b_significand, &b_exponent);

  if (a_exponent < b_exponent ||
      (a_exponent == b_exponent && a_significand < b_significand))
    return a;

  /* Normalized significands have equal precision, so a starts below 2*b. */
  uint64_t remainder = a_significand >= b_significand
                           ? a_significand - b_significand
                           : a_significand;
  unsigned exponent_difference = (unsigned)(a_exponent - b_exponent);
  /* Binary64's normalized exponent range bounds this loop to 2097 steps. */
  for (unsigned i = 0; i < exponent_difference; ++i) {
    remainder <<= 1;
    if (remainder >= b_significand)
      remainder -= b_significand;
  }

  uint64_t sign = a & format.sign_mask;
  if (!remainder)
    return sign;

  unsigned length = bit_length(remainder);
  int result_exponent = b_exponent + (int)length - 1 -
                        (int)format.fraction_bits;
  if (result_exponent >= format.minimum_exponent) {
    unsigned precision = format.fraction_bits + 1;
    uint64_t normalized = remainder << (precision - length);
    uint64_t encoded_exponent =
        (uint64_t)(result_exponent + (int)format.bias)
        << format.fraction_bits;
    return sign | encoded_exponent | (normalized & format.fraction_mask);
  }

  int subnormal_shift = b_exponent - format.minimum_exponent;
  uint64_t subnormal_fraction =
      subnormal_shift >= 0 ? remainder << (unsigned)subnormal_shift
                           : remainder >> (unsigned)(-subnormal_shift);
  return sign | subnormal_fraction;
}
