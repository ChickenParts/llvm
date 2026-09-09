//===-- softdouble.c - IEEE-754 binary64 arithmetic for Mac 68K -*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Integer-only compiler-runtime entry points for the M68000 soft-float ABI.
// Arithmetic uses IEEE-754 round-to-nearest, ties-to-even and preserves signed
// zero, infinities, subnormals, and quiet NaN payloads. Floating-point status
// flags and alternate rounding modes are intentionally outside this bootstrap
// runtime.
//
// The implementation uses the target's integer compiler-runtime helpers for
// 64-bit shifts, comparisons, and multiplication. It deliberately contains no
// floating arithmetic, so compiling it for a soft-float target cannot recurse
// through the routines defined here.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_sd_u32;
typedef unsigned long long mac68k_sd_u64;

_Static_assert(sizeof(double) == 8, "classic Mac binary64 must be 64 bits");
_Static_assert(sizeof(mac68k_sd_u32) == 4, "soft-double word must be 32 bits");
_Static_assert(sizeof(mac68k_sd_u64) == 8,
               "soft-double wide word must be 64 bits");

union mac68k_sd_bits {
  double value;
  mac68k_sd_u64 bits;
};

#define MAC68K_SD_SIGN ((mac68k_sd_u64)1u << 63)
#define MAC68K_SD_ABS (~MAC68K_SD_SIGN)
#define MAC68K_SD_FRACTION (((mac68k_sd_u64)1u << 52) - 1u)
#define MAC68K_SD_IMPLICIT ((mac68k_sd_u64)1u << 52)
#define MAC68K_SD_QUIET ((mac68k_sd_u64)1u << 51)
#define MAC68K_SD_INFINITY ((mac68k_sd_u64)0x7ffu << 52)
#define MAC68K_SD_QNAN (MAC68K_SD_INFINITY | MAC68K_SD_QUIET)
#define MAC68K_SD_EXTENDED_IMPLICIT (MAC68K_SD_IMPLICIT << 3)

struct mac68k_sd_finite {
  int exponent;
  mac68k_sd_u64 significand;
};

struct mac68k_sd_wide {
  mac68k_sd_u64 high;
  mac68k_sd_u64 low;
};

static mac68k_sd_u64 mac68k_sd_to_bits(double value) {
  union mac68k_sd_bits result;
  result.value = value;
  return result.bits;
}

static double mac68k_sd_from_bits(mac68k_sd_u64 bits) {
  union mac68k_sd_bits result;
  result.bits = bits;
  return result.value;
}

static int mac68k_sd_is_nan(mac68k_sd_u64 bits) {
  return (bits & MAC68K_SD_ABS) > MAC68K_SD_INFINITY;
}

static mac68k_sd_u64 mac68k_sd_quiet_nan(mac68k_sd_u64 bits) {
  return bits | MAC68K_SD_QUIET;
}

static mac68k_sd_u64 mac68k_sd_shift_right_jam(mac68k_sd_u64 value,
                                                unsigned int distance) {
  if (distance == 0u)
    return value;
  if (distance < 64u) {
    mac68k_sd_u64 discarded =
        value & (((mac68k_sd_u64)1u << distance) - 1u);
    return (value >> distance) | (discarded != 0u);
  }
  return value != 0u;
}

static void mac68k_sd_unpack_finite(mac68k_sd_u64 bits,
                                    struct mac68k_sd_finite *result) {
  mac68k_sd_u64 raw_exponent = (bits >> 52) & 0x7ffu;
  mac68k_sd_u64 fraction = bits & MAC68K_SD_FRACTION;

  if (raw_exponent != 0u) {
    result->exponent = (int)raw_exponent - 1023;
    result->significand = MAC68K_SD_IMPLICIT | fraction;
    return;
  }

  result->exponent = -1022;
  result->significand = fraction;
  while ((result->significand & MAC68K_SD_IMPLICIT) == 0u) {
    result->significand <<= 1;
    --result->exponent;
  }
}

static mac68k_sd_u64 mac68k_sd_round_pack(mac68k_sd_u64 sign, int exponent,
                                          mac68k_sd_u64 significand) {
  mac68k_sd_u64 rounded;
  unsigned int round_bits;

  if (significand == 0u)
    return sign;

  while (significand >= (MAC68K_SD_EXTENDED_IMPLICIT << 1)) {
    significand = mac68k_sd_shift_right_jam(significand, 1u);
    ++exponent;
  }
  while (significand < MAC68K_SD_EXTENDED_IMPLICIT) {
    significand <<= 1;
    --exponent;
  }

  if (exponent > 1023)
    return sign | MAC68K_SD_INFINITY;

  if (exponent < -1022) {
    significand = mac68k_sd_shift_right_jam(
        significand, (unsigned int)(-1022 - exponent));
    exponent = -1022;
  }

  round_bits = (unsigned int)(significand & 7u);
  rounded = significand >> 3;
  if (round_bits > 4u ||
      (round_bits == 4u && (rounded & 1u) != 0u))
    ++rounded;

  if (rounded >= (MAC68K_SD_IMPLICIT << 1)) {
    rounded >>= 1;
    ++exponent;
  }
  if (exponent > 1023)
    return sign | MAC68K_SD_INFINITY;
  if (rounded == 0u)
    return sign;

  if (exponent == -1022 && rounded < MAC68K_SD_IMPLICIT)
    return sign | rounded;

  return sign | ((mac68k_sd_u64)(exponent + 1023) << 52) |
         (rounded & MAC68K_SD_FRACTION);
}

static mac68k_sd_u64 mac68k_sd_add_bits(mac68k_sd_u64 a_bits,
                                        mac68k_sd_u64 b_bits) {
  mac68k_sd_u64 a_abs = a_bits & MAC68K_SD_ABS;
  mac68k_sd_u64 b_abs = b_bits & MAC68K_SD_ABS;
  struct mac68k_sd_finite a;
  struct mac68k_sd_finite b;
  mac68k_sd_u64 a_significand;
  mac68k_sd_u64 b_significand;
  mac68k_sd_u64 result;
  mac68k_sd_u64 result_sign;

  if (mac68k_sd_is_nan(a_bits))
    return mac68k_sd_quiet_nan(a_bits);
  if (mac68k_sd_is_nan(b_bits))
    return mac68k_sd_quiet_nan(b_bits);

  if (a_abs == MAC68K_SD_INFINITY) {
    if (b_abs == MAC68K_SD_INFINITY &&
        ((a_bits ^ b_bits) & MAC68K_SD_SIGN) != 0u)
      return MAC68K_SD_QNAN;
    return a_bits;
  }
  if (b_abs == MAC68K_SD_INFINITY)
    return b_bits;

  if (a_abs == 0u) {
    if (b_abs == 0u)
      return a_bits & b_bits;
    return b_bits;
  }
  if (b_abs == 0u)
    return a_bits;

  if (b_abs > a_abs) {
    mac68k_sd_u64 temporary = a_bits;
    a_bits = b_bits;
    b_bits = temporary;
  }

  mac68k_sd_unpack_finite(a_bits, &a);
  mac68k_sd_unpack_finite(b_bits, &b);
  a_significand = a.significand << 3;
  b_significand = b.significand << 3;
  if (a.exponent != b.exponent)
    b_significand = mac68k_sd_shift_right_jam(
        b_significand, (unsigned int)(a.exponent - b.exponent));

  result_sign = a_bits & MAC68K_SD_SIGN;
  if (((a_bits ^ b_bits) & MAC68K_SD_SIGN) != 0u) {
    result = a_significand - b_significand;
    if (result == 0u)
      return 0u;
  } else {
    result = a_significand + b_significand;
  }
  return mac68k_sd_round_pack(result_sign, a.exponent, result);
}

static struct mac68k_sd_wide mac68k_sd_multiply_wide(mac68k_sd_u64 left,
                                                      mac68k_sd_u64 right) {
  mac68k_sd_u64 left_low = (mac68k_sd_u32)left;
  mac68k_sd_u64 left_high = left >> 32;
  mac68k_sd_u64 right_low = (mac68k_sd_u32)right;
  mac68k_sd_u64 right_high = right >> 32;
  mac68k_sd_u64 product_ll = left_low * right_low;
  mac68k_sd_u64 product_lh = left_low * right_high;
  mac68k_sd_u64 product_hl = left_high * right_low;
  mac68k_sd_u64 product_hh = left_high * right_high;
  mac68k_sd_u64 middle = (product_ll >> 32) +
                         (mac68k_sd_u32)product_lh +
                         (mac68k_sd_u32)product_hl;
  struct mac68k_sd_wide result;

  result.low = (middle << 32) | (mac68k_sd_u32)product_ll;
  result.high = product_hh + (product_lh >> 32) +
                (product_hl >> 32) + (middle >> 32);
  return result;
}

static mac68k_sd_u64 mac68k_sd_wide_shift_right_jam(
    struct mac68k_sd_wide value, unsigned int distance) {
  mac68k_sd_u64 result;
  mac68k_sd_u64 discarded;

  /* Every current caller extracts a 56-bit result from a 106-bit product. */
  result = (value.high << (64u - distance)) | (value.low >> distance);
  discarded = value.low & (((mac68k_sd_u64)1u << distance) - 1u);
  return result | (discarded != 0u);
}

double __adddf3(double a, double b) {
  return mac68k_sd_from_bits(
      mac68k_sd_add_bits(mac68k_sd_to_bits(a), mac68k_sd_to_bits(b)));
}

double __subdf3(double a, double b) {
  return mac68k_sd_from_bits(mac68k_sd_add_bits(
      mac68k_sd_to_bits(a), mac68k_sd_to_bits(b) ^ MAC68K_SD_SIGN));
}

double __muldf3(double a, double b) {
  mac68k_sd_u64 a_bits = mac68k_sd_to_bits(a);
  mac68k_sd_u64 b_bits = mac68k_sd_to_bits(b);
  mac68k_sd_u64 a_abs = a_bits & MAC68K_SD_ABS;
  mac68k_sd_u64 b_abs = b_bits & MAC68K_SD_ABS;
  mac68k_sd_u64 sign = (a_bits ^ b_bits) & MAC68K_SD_SIGN;
  struct mac68k_sd_finite a_finite;
  struct mac68k_sd_finite b_finite;
  struct mac68k_sd_wide product;
  mac68k_sd_u64 extended;
  int exponent;

  if (mac68k_sd_is_nan(a_bits))
    return mac68k_sd_from_bits(mac68k_sd_quiet_nan(a_bits));
  if (mac68k_sd_is_nan(b_bits))
    return mac68k_sd_from_bits(mac68k_sd_quiet_nan(b_bits));

  if (a_abs == MAC68K_SD_INFINITY || b_abs == MAC68K_SD_INFINITY) {
    if (a_abs == 0u || b_abs == 0u)
      return mac68k_sd_from_bits(MAC68K_SD_QNAN);
    return mac68k_sd_from_bits(sign | MAC68K_SD_INFINITY);
  }
  if (a_abs == 0u || b_abs == 0u)
    return mac68k_sd_from_bits(sign);

  mac68k_sd_unpack_finite(a_bits, &a_finite);
  mac68k_sd_unpack_finite(b_bits, &b_finite);
  product = mac68k_sd_multiply_wide(a_finite.significand,
                                    b_finite.significand);
  exponent = a_finite.exponent + b_finite.exponent;

  if ((product.high & ((mac68k_sd_u64)1u << 41)) != 0u) {
    extended = mac68k_sd_wide_shift_right_jam(product, 50u);
    ++exponent;
  } else {
    extended = mac68k_sd_wide_shift_right_jam(product, 49u);
  }
  return mac68k_sd_from_bits(
      mac68k_sd_round_pack(sign, exponent, extended));
}

double __divdf3(double a, double b) {
  mac68k_sd_u64 a_bits = mac68k_sd_to_bits(a);
  mac68k_sd_u64 b_bits = mac68k_sd_to_bits(b);
  mac68k_sd_u64 a_abs = a_bits & MAC68K_SD_ABS;
  mac68k_sd_u64 b_abs = b_bits & MAC68K_SD_ABS;
  mac68k_sd_u64 sign = (a_bits ^ b_bits) & MAC68K_SD_SIGN;
  struct mac68k_sd_finite a_finite;
  struct mac68k_sd_finite b_finite;
  mac68k_sd_u64 quotient;
  mac68k_sd_u64 remainder;
  int exponent;

  if (mac68k_sd_is_nan(a_bits))
    return mac68k_sd_from_bits(mac68k_sd_quiet_nan(a_bits));
  if (mac68k_sd_is_nan(b_bits))
    return mac68k_sd_from_bits(mac68k_sd_quiet_nan(b_bits));

  if (a_abs == MAC68K_SD_INFINITY) {
    if (b_abs == MAC68K_SD_INFINITY)
      return mac68k_sd_from_bits(MAC68K_SD_QNAN);
    return mac68k_sd_from_bits(sign | MAC68K_SD_INFINITY);
  }
  if (b_abs == MAC68K_SD_INFINITY)
    return mac68k_sd_from_bits(sign);
  if (a_abs == 0u) {
    if (b_abs == 0u)
      return mac68k_sd_from_bits(MAC68K_SD_QNAN);
    return mac68k_sd_from_bits(sign);
  }
  if (b_abs == 0u)
    return mac68k_sd_from_bits(sign | MAC68K_SD_INFINITY);

  mac68k_sd_unpack_finite(a_bits, &a_finite);
  mac68k_sd_unpack_finite(b_bits, &b_finite);
  exponent = a_finite.exponent - b_finite.exponent;
  if (a_finite.significand < b_finite.significand) {
    a_finite.significand <<= 1;
    --exponent;
  }

  remainder = a_finite.significand - b_finite.significand;
  quotient = 1u;
  for (unsigned int bit = 0; bit != 55u; ++bit) {
    remainder <<= 1;
    quotient <<= 1;
    if (remainder >= b_finite.significand) {
      remainder -= b_finite.significand;
      quotient |= 1u;
    }
  }
  if (remainder != 0u)
    quotient |= 1u;

  return mac68k_sd_from_bits(
      mac68k_sd_round_pack(sign, exponent, quotient));
}

double __negdf2(double value) {
  return mac68k_sd_from_bits(mac68k_sd_to_bits(value) ^ MAC68K_SD_SIGN);
}

#undef MAC68K_SD_EXTENDED_IMPLICIT
#undef MAC68K_SD_QNAN
#undef MAC68K_SD_INFINITY
#undef MAC68K_SD_QUIET
#undef MAC68K_SD_IMPLICIT
#undef MAC68K_SD_FRACTION
#undef MAC68K_SD_ABS
#undef MAC68K_SD_SIGN

#if defined(__clang__)
#pragma clang optimize on
#endif
