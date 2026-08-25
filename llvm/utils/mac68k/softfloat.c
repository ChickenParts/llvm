//===-- softfloat.c - IEEE-754 binary32 arithmetic for Mac 68K --*- C -*-===//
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
// The algorithms are deliberately expressed without floating arithmetic so
// compiling this file for a soft-float target cannot recursively call the
// routines it defines.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_sf_u32;
typedef unsigned long long mac68k_sf_u64;

_Static_assert(sizeof(float) == 4, "classic Mac binary32 must be 32 bits");
_Static_assert(sizeof(mac68k_sf_u32) == 4, "soft-float word must be 32 bits");
_Static_assert(sizeof(mac68k_sf_u64) == 8, "soft-float wide word must be 64 bits");

union mac68k_sf_bits {
  float value;
  mac68k_sf_u32 bits;
};

enum {
  MAC68K_SF_SIGN = 0x80000000u,
  MAC68K_SF_ABS = 0x7fffffffu,
  MAC68K_SF_EXPONENT = 0x7f800000u,
  MAC68K_SF_FRACTION = 0x007fffffu,
  MAC68K_SF_IMPLICIT = 0x00800000u,
  MAC68K_SF_QUIET = 0x00400000u,
  MAC68K_SF_INFINITY = 0x7f800000u,
  MAC68K_SF_QNAN = 0x7fc00000u,
};

#define MAC68K_SF_EXTENDED_IMPLICIT                                         \
  ((mac68k_sf_u64)MAC68K_SF_IMPLICIT << 3)

struct mac68k_sf_finite {
  int exponent;
  mac68k_sf_u32 significand;
};

static mac68k_sf_u32 mac68k_sf_to_bits(float value) {
  union mac68k_sf_bits result;
  result.value = value;
  return result.bits;
}

static float mac68k_sf_from_bits(mac68k_sf_u32 bits) {
  union mac68k_sf_bits result;
  result.bits = bits;
  return result.value;
}

static int mac68k_sf_is_nan(mac68k_sf_u32 bits) {
  return (bits & MAC68K_SF_ABS) > MAC68K_SF_INFINITY;
}

static mac68k_sf_u32 mac68k_sf_quiet_nan(mac68k_sf_u32 bits) {
  return bits | MAC68K_SF_QUIET;
}

static mac68k_sf_u64 mac68k_sf_shift_right_jam(mac68k_sf_u64 value,
                                                unsigned int distance) {
  if (distance == 0u)
    return value;
  if (distance < 64u) {
    mac68k_sf_u64 discarded =
        value & (((mac68k_sf_u64)1u << distance) - 1u);
    return (value >> distance) | (discarded != 0u);
  }
  return value != 0u;
}

static void mac68k_sf_unpack_finite(mac68k_sf_u32 bits,
                                    struct mac68k_sf_finite *result) {
  mac68k_sf_u32 raw_exponent = (bits >> 23) & 0xffu;
  mac68k_sf_u32 fraction = bits & MAC68K_SF_FRACTION;

  if (raw_exponent != 0u) {
    result->exponent = (int)raw_exponent - 127;
    result->significand = MAC68K_SF_IMPLICIT | fraction;
    return;
  }

  result->exponent = -126;
  result->significand = fraction;
  while ((result->significand & MAC68K_SF_IMPLICIT) == 0u) {
    result->significand <<= 1;
    --result->exponent;
  }
}

static mac68k_sf_u32 mac68k_sf_round_pack(mac68k_sf_u32 sign, int exponent,
                                          mac68k_sf_u64 significand) {
  mac68k_sf_u32 rounded;
  mac68k_sf_u32 round_bits;

  if (significand == 0u)
    return sign;

  while (significand >= (MAC68K_SF_EXTENDED_IMPLICIT << 1)) {
    significand = mac68k_sf_shift_right_jam(significand, 1u);
    ++exponent;
  }
  while (significand < MAC68K_SF_EXTENDED_IMPLICIT) {
    significand <<= 1;
    --exponent;
  }

  if (exponent > 127)
    return sign | MAC68K_SF_INFINITY;

  if (exponent < -126) {
    significand = mac68k_sf_shift_right_jam(
        significand, (unsigned int)(-126 - exponent));
    exponent = -126;
  }

  round_bits = (mac68k_sf_u32)significand & 7u;
  rounded = (mac68k_sf_u32)(significand >> 3);
  if (round_bits > 4u ||
      (round_bits == 4u && (rounded & 1u) != 0u))
    ++rounded;

  if (rounded >= (MAC68K_SF_IMPLICIT << 1)) {
    rounded >>= 1;
    ++exponent;
  }
  if (exponent > 127)
    return sign | MAC68K_SF_INFINITY;
  if (rounded == 0u)
    return sign;

  if (exponent == -126 && rounded < MAC68K_SF_IMPLICIT)
    return sign | rounded;

  return sign | (mac68k_sf_u32)(exponent + 127) << 23 |
         (rounded & MAC68K_SF_FRACTION);
}

static mac68k_sf_u32 mac68k_sf_add_bits(mac68k_sf_u32 a_bits,
                                        mac68k_sf_u32 b_bits) {
  mac68k_sf_u32 a_abs = a_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 b_abs = b_bits & MAC68K_SF_ABS;
  struct mac68k_sf_finite a;
  struct mac68k_sf_finite b;
  mac68k_sf_u64 a_significand;
  mac68k_sf_u64 b_significand;
  mac68k_sf_u64 result;
  mac68k_sf_u32 result_sign;

  if (mac68k_sf_is_nan(a_bits))
    return mac68k_sf_quiet_nan(a_bits);
  if (mac68k_sf_is_nan(b_bits))
    return mac68k_sf_quiet_nan(b_bits);

  if (a_abs == MAC68K_SF_INFINITY) {
    if (b_abs == MAC68K_SF_INFINITY &&
        ((a_bits ^ b_bits) & MAC68K_SF_SIGN) != 0u)
      return MAC68K_SF_QNAN;
    return a_bits;
  }
  if (b_abs == MAC68K_SF_INFINITY)
    return b_bits;

  if (a_abs == 0u) {
    if (b_abs == 0u)
      return a_bits & b_bits;
    return b_bits;
  }
  if (b_abs == 0u)
    return a_bits;

  if (b_abs > a_abs) {
    mac68k_sf_u32 temporary = a_bits;
    a_bits = b_bits;
    b_bits = temporary;
  }

  mac68k_sf_unpack_finite(a_bits, &a);
  mac68k_sf_unpack_finite(b_bits, &b);
  a_significand = (mac68k_sf_u64)a.significand << 3;
  b_significand = (mac68k_sf_u64)b.significand << 3;
  if (a.exponent != b.exponent)
    b_significand = mac68k_sf_shift_right_jam(
        b_significand, (unsigned int)(a.exponent - b.exponent));

  result_sign = a_bits & MAC68K_SF_SIGN;
  if (((a_bits ^ b_bits) & MAC68K_SF_SIGN) != 0u) {
    result = a_significand - b_significand;
    if (result == 0u)
      return 0u;
  } else {
    result = a_significand + b_significand;
  }
  return mac68k_sf_round_pack(result_sign, a.exponent, result);
}

float __addsf3(float a, float b) {
  return mac68k_sf_from_bits(
      mac68k_sf_add_bits(mac68k_sf_to_bits(a), mac68k_sf_to_bits(b)));
}

float __subsf3(float a, float b) {
  return mac68k_sf_from_bits(mac68k_sf_add_bits(
      mac68k_sf_to_bits(a), mac68k_sf_to_bits(b) ^ MAC68K_SF_SIGN));
}

float __mulsf3(float a, float b) {
  mac68k_sf_u32 a_bits = mac68k_sf_to_bits(a);
  mac68k_sf_u32 b_bits = mac68k_sf_to_bits(b);
  mac68k_sf_u32 a_abs = a_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 b_abs = b_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 sign = (a_bits ^ b_bits) & MAC68K_SF_SIGN;
  struct mac68k_sf_finite a_finite;
  struct mac68k_sf_finite b_finite;
  mac68k_sf_u64 product;
  mac68k_sf_u64 extended;
  int exponent;

  if (mac68k_sf_is_nan(a_bits))
    return mac68k_sf_from_bits(mac68k_sf_quiet_nan(a_bits));
  if (mac68k_sf_is_nan(b_bits))
    return mac68k_sf_from_bits(mac68k_sf_quiet_nan(b_bits));

  if (a_abs == MAC68K_SF_INFINITY || b_abs == MAC68K_SF_INFINITY) {
    if (a_abs == 0u || b_abs == 0u)
      return mac68k_sf_from_bits(MAC68K_SF_QNAN);
    return mac68k_sf_from_bits(sign | MAC68K_SF_INFINITY);
  }
  if (a_abs == 0u || b_abs == 0u)
    return mac68k_sf_from_bits(sign);

  mac68k_sf_unpack_finite(a_bits, &a_finite);
  mac68k_sf_unpack_finite(b_bits, &b_finite);
  product = (mac68k_sf_u64)a_finite.significand *
            (mac68k_sf_u64)b_finite.significand;
  exponent = a_finite.exponent + b_finite.exponent;

  if ((product & ((mac68k_sf_u64)1u << 47)) != 0u) {
    extended = mac68k_sf_shift_right_jam(product, 21u);
    ++exponent;
  } else {
    extended = mac68k_sf_shift_right_jam(product, 20u);
  }
  return mac68k_sf_from_bits(
      mac68k_sf_round_pack(sign, exponent, extended));
}

float __divsf3(float a, float b) {
  mac68k_sf_u32 a_bits = mac68k_sf_to_bits(a);
  mac68k_sf_u32 b_bits = mac68k_sf_to_bits(b);
  mac68k_sf_u32 a_abs = a_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 b_abs = b_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 sign = (a_bits ^ b_bits) & MAC68K_SF_SIGN;
  struct mac68k_sf_finite a_finite;
  struct mac68k_sf_finite b_finite;
  mac68k_sf_u64 numerator;
  mac68k_sf_u64 quotient;
  mac68k_sf_u64 remainder;
  int exponent;

  if (mac68k_sf_is_nan(a_bits))
    return mac68k_sf_from_bits(mac68k_sf_quiet_nan(a_bits));
  if (mac68k_sf_is_nan(b_bits))
    return mac68k_sf_from_bits(mac68k_sf_quiet_nan(b_bits));

  if (a_abs == MAC68K_SF_INFINITY) {
    if (b_abs == MAC68K_SF_INFINITY)
      return mac68k_sf_from_bits(MAC68K_SF_QNAN);
    return mac68k_sf_from_bits(sign | MAC68K_SF_INFINITY);
  }
  if (b_abs == MAC68K_SF_INFINITY)
    return mac68k_sf_from_bits(sign);
  if (a_abs == 0u) {
    if (b_abs == 0u)
      return mac68k_sf_from_bits(MAC68K_SF_QNAN);
    return mac68k_sf_from_bits(sign);
  }
  if (b_abs == 0u)
    return mac68k_sf_from_bits(sign | MAC68K_SF_INFINITY);

  mac68k_sf_unpack_finite(a_bits, &a_finite);
  mac68k_sf_unpack_finite(b_bits, &b_finite);
  exponent = a_finite.exponent - b_finite.exponent;
  if (a_finite.significand < b_finite.significand) {
    a_finite.significand <<= 1;
    --exponent;
  }

  numerator = (mac68k_sf_u64)a_finite.significand << 26;
  quotient = numerator / b_finite.significand;
  remainder = numerator - quotient * b_finite.significand;
  if (remainder != 0u)
    quotient |= 1u;

  return mac68k_sf_from_bits(
      mac68k_sf_round_pack(sign, exponent, quotient));
}

float __negsf2(float value) {
  return mac68k_sf_from_bits(mac68k_sf_to_bits(value) ^ MAC68K_SF_SIGN);
}

static int mac68k_sf_compare_numbers(mac68k_sf_u32 a_bits,
                                     mac68k_sf_u32 b_bits) {
  mac68k_sf_u32 a_abs = a_bits & MAC68K_SF_ABS;
  mac68k_sf_u32 b_abs = b_bits & MAC68K_SF_ABS;
  int a_negative = (a_bits & MAC68K_SF_SIGN) != 0u;
  int b_negative = (b_bits & MAC68K_SF_SIGN) != 0u;

  if ((a_abs | b_abs) == 0u)
    return 0;
  if (a_negative != b_negative)
    return a_negative ? -1 : 1;
  if (a_abs == b_abs)
    return 0;
  if (a_negative)
    return a_abs > b_abs ? -1 : 1;
  return a_abs < b_abs ? -1 : 1;
}

int __lesf2(float a, float b) {
  mac68k_sf_u32 a_bits = mac68k_sf_to_bits(a);
  mac68k_sf_u32 b_bits = mac68k_sf_to_bits(b);
  if (mac68k_sf_is_nan(a_bits) || mac68k_sf_is_nan(b_bits))
    return 1;
  return mac68k_sf_compare_numbers(a_bits, b_bits);
}

int __gesf2(float a, float b) {
  mac68k_sf_u32 a_bits = mac68k_sf_to_bits(a);
  mac68k_sf_u32 b_bits = mac68k_sf_to_bits(b);
  if (mac68k_sf_is_nan(a_bits) || mac68k_sf_is_nan(b_bits))
    return -1;
  return mac68k_sf_compare_numbers(a_bits, b_bits);
}

int __unordsf2(float a, float b) {
  return mac68k_sf_is_nan(mac68k_sf_to_bits(a)) ||
         mac68k_sf_is_nan(mac68k_sf_to_bits(b));
}

int __cmpsf2(float a, float b) { return __lesf2(a, b); }
int __eqsf2(float a, float b) { return __lesf2(a, b); }
int __ltsf2(float a, float b) { return __lesf2(a, b); }
int __nesf2(float a, float b) { return __lesf2(a, b); }
int __gtsf2(float a, float b) { return __gesf2(a, b); }

#undef MAC68K_SF_EXTENDED_IMPLICIT
