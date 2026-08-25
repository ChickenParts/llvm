//===-- fpconv.c - IEEE-754 conversions for classic Mac 68K ----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Integer-only implementations of the compiler-runtime conversions required by
// LLVM's soft-float legalization. The routines assume the IEEE-754 binary32 and
// binary64 interchange formats used by Clang's M68k target and implement the
// default round-to-nearest, ties-to-even mode.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __INT32_TYPE__ mac68k_fp_s32;
typedef __UINT32_TYPE__ mac68k_fp_u32;
typedef long long mac68k_fp_s64;
typedef unsigned long long mac68k_fp_u64;

_Static_assert(sizeof(float) == 4, "classic Mac soft float requires binary32");
_Static_assert(sizeof(double) == 8, "classic Mac soft float requires binary64");

union mac68k_fp32_bits {
  float value;
  mac68k_fp_u32 bits;
};

union mac68k_fp64_bits {
  double value;
  mac68k_fp_u64 bits;
};

int __clzsi2(mac68k_fp_u32 value);
int __clzdi2(mac68k_fp_u64 value);

static float mac68k_float_from_bits(mac68k_fp_u32 bits) {
  union mac68k_fp32_bits value;
  value.bits = bits;
  return value.value;
}

static mac68k_fp_u32 mac68k_float_to_bits(float value) {
  union mac68k_fp32_bits bits;
  bits.value = value;
  return bits.bits;
}

static double mac68k_double_from_bits(mac68k_fp_u64 bits) {
  union mac68k_fp64_bits value;
  value.bits = bits;
  return value.value;
}

static mac68k_fp_u64 mac68k_double_to_bits(double value) {
  union mac68k_fp64_bits bits;
  bits.value = value;
  return bits.bits;
}

static mac68k_fp_u64 mac68k_round_unsigned_to_ieee(
    mac68k_fp_u64 magnitude, unsigned int fraction_bits,
    unsigned int exponent_bias) {
  unsigned int exponent;
  unsigned int shift;
  mac68k_fp_u64 significand;
  mac68k_fp_u64 fraction_mask =
      ((mac68k_fp_u64)1u << fraction_bits) - 1u;

  if (magnitude == 0u)
    return 0u;

  exponent = 63u - (unsigned int)__clzdi2(magnitude);
  if (exponent <= fraction_bits) {
    significand = magnitude << (fraction_bits - exponent);
  } else {
    mac68k_fp_u64 remainder;
    mac68k_fp_u64 halfway;

    shift = exponent - fraction_bits;
    significand = magnitude >> shift;
    remainder = magnitude & (((mac68k_fp_u64)1u << shift) - 1u);
    halfway = (mac68k_fp_u64)1u << (shift - 1u);
    if (remainder > halfway ||
        (remainder == halfway && (significand & 1u) != 0u))
      ++significand;

    if (significand == ((mac68k_fp_u64)1u << (fraction_bits + 1u))) {
      significand >>= 1;
      ++exponent;
    }
  }

  return ((mac68k_fp_u64)(exponent + exponent_bias) << fraction_bits) |
         (significand & fraction_mask);
}

static mac68k_fp_u64 mac68k_signed_magnitude(mac68k_fp_s64 value) {
  mac68k_fp_u64 bits = (mac68k_fp_u64)value;
  return value < 0 ? 0u - bits : bits;
}

float __floatsisf(mac68k_fp_s32 value) {
  mac68k_fp_u32 sign = value < 0 ? 0x80000000u : 0u;
  mac68k_fp_u64 magnitude =
      mac68k_signed_magnitude((mac68k_fp_s64)value);
  return mac68k_float_from_bits(
      sign | (mac68k_fp_u32)mac68k_round_unsigned_to_ieee(magnitude, 23u,
                                                           127u));
}

float __floatunsisf(mac68k_fp_u32 value) {
  return mac68k_float_from_bits((mac68k_fp_u32)mac68k_round_unsigned_to_ieee(
      (mac68k_fp_u64)value, 23u, 127u));
}

float __floatdisf(mac68k_fp_s64 value) {
  mac68k_fp_u32 sign = value < 0 ? 0x80000000u : 0u;
  return mac68k_float_from_bits(
      sign | (mac68k_fp_u32)mac68k_round_unsigned_to_ieee(
                 mac68k_signed_magnitude(value), 23u, 127u));
}

float __floatundisf(mac68k_fp_u64 value) {
  return mac68k_float_from_bits(
      (mac68k_fp_u32)mac68k_round_unsigned_to_ieee(value, 23u, 127u));
}

double __floatsidf(mac68k_fp_s32 value) {
  mac68k_fp_u64 sign = value < 0 ? (mac68k_fp_u64)1u << 63 : 0u;
  return mac68k_double_from_bits(
      sign | mac68k_round_unsigned_to_ieee(
                 mac68k_signed_magnitude((mac68k_fp_s64)value), 52u, 1023u));
}

double __floatunsidf(mac68k_fp_u32 value) {
  return mac68k_double_from_bits(mac68k_round_unsigned_to_ieee(
      (mac68k_fp_u64)value, 52u, 1023u));
}

double __floatdidf(mac68k_fp_s64 value) {
  mac68k_fp_u64 sign = value < 0 ? (mac68k_fp_u64)1u << 63 : 0u;
  return mac68k_double_from_bits(
      sign | mac68k_round_unsigned_to_ieee(mac68k_signed_magnitude(value), 52u,
                                            1023u));
}

double __floatundidf(mac68k_fp_u64 value) {
  return mac68k_double_from_bits(
      mac68k_round_unsigned_to_ieee(value, 52u, 1023u));
}

static mac68k_fp_u64 mac68k_fp_magnitude(mac68k_fp_u64 fraction,
                                         unsigned int fraction_bits,
                                         int exponent) {
  mac68k_fp_u64 significand =
      ((mac68k_fp_u64)1u << fraction_bits) | fraction;

  if (exponent < (int)fraction_bits)
    return significand >> (fraction_bits - (unsigned int)exponent);
  return significand << ((unsigned int)exponent - fraction_bits);
}

static mac68k_fp_s64 mac68k_fix_signed(mac68k_fp_u64 bits,
                                       unsigned int source_fraction_bits,
                                       unsigned int source_exponent_bits,
                                       int source_exponent_bias,
                                       unsigned int destination_bits) {
  mac68k_fp_u64 fraction_mask =
      ((mac68k_fp_u64)1u << source_fraction_bits) - 1u;
  mac68k_fp_u64 exponent_mask =
      ((mac68k_fp_u64)1u << source_exponent_bits) - 1u;
  mac68k_fp_u64 sign = bits >> (source_fraction_bits + source_exponent_bits);
  mac68k_fp_u64 raw_exponent =
      (bits >> source_fraction_bits) & exponent_mask;
  mac68k_fp_u64 fraction = bits & fraction_mask;
  int exponent;
  mac68k_fp_u64 magnitude;
  mac68k_fp_u64 sign_limit = (mac68k_fp_u64)1u << (destination_bits - 1u);
  mac68k_fp_s64 maximum = (mac68k_fp_s64)(sign_limit - 1u);
  mac68k_fp_s64 minimum = (mac68k_fp_s64)sign_limit;

  if (raw_exponent == exponent_mask)
    return sign != 0u ? minimum : maximum;

  exponent = raw_exponent == 0u
                 ? 1 - source_exponent_bias
                 : (int)raw_exponent - source_exponent_bias;
  if (exponent < 0)
    return 0;
  if ((unsigned int)exponent >= destination_bits - 1u)
    return sign != 0u ? minimum : maximum;

  magnitude = mac68k_fp_magnitude(fraction, source_fraction_bits, exponent);
  if (sign != 0u)
    return (mac68k_fp_s64)(0u - magnitude);
  return (mac68k_fp_s64)magnitude;
}

static mac68k_fp_u64 mac68k_fix_unsigned(mac68k_fp_u64 bits,
                                         unsigned int source_fraction_bits,
                                         unsigned int source_exponent_bits,
                                         int source_exponent_bias,
                                         unsigned int destination_bits) {
  mac68k_fp_u64 fraction_mask =
      ((mac68k_fp_u64)1u << source_fraction_bits) - 1u;
  mac68k_fp_u64 exponent_mask =
      ((mac68k_fp_u64)1u << source_exponent_bits) - 1u;
  mac68k_fp_u64 sign = bits >> (source_fraction_bits + source_exponent_bits);
  mac68k_fp_u64 raw_exponent =
      (bits >> source_fraction_bits) & exponent_mask;
  mac68k_fp_u64 fraction = bits & fraction_mask;
  int exponent;

  if (sign != 0u)
    return 0u;
  if (raw_exponent == exponent_mask)
    return destination_bits == 64u
               ? ~(mac68k_fp_u64)0u
               : ((mac68k_fp_u64)1u << destination_bits) - 1u;

  exponent = raw_exponent == 0u
                 ? 1 - source_exponent_bias
                 : (int)raw_exponent - source_exponent_bias;
  if (exponent < 0)
    return 0u;
  if ((unsigned int)exponent >= destination_bits)
    return destination_bits == 64u
               ? ~(mac68k_fp_u64)0u
               : ((mac68k_fp_u64)1u << destination_bits) - 1u;
  return mac68k_fp_magnitude(fraction, source_fraction_bits, exponent);
}

mac68k_fp_s32 __fixsfsi(float value) {
  return (mac68k_fp_s32)mac68k_fix_signed(mac68k_float_to_bits(value), 23u, 8u,
                                          127, 32u);
}

mac68k_fp_u32 __fixunssfsi(float value) {
  return (mac68k_fp_u32)mac68k_fix_unsigned(
      mac68k_float_to_bits(value), 23u, 8u, 127, 32u);
}

mac68k_fp_s64 __fixsfdi(float value) {
  return mac68k_fix_signed(mac68k_float_to_bits(value), 23u, 8u, 127, 64u);
}

mac68k_fp_u64 __fixunssfdi(float value) {
  return mac68k_fix_unsigned(mac68k_float_to_bits(value), 23u, 8u, 127, 64u);
}

mac68k_fp_s32 __fixdfsi(double value) {
  return (mac68k_fp_s32)mac68k_fix_signed(mac68k_double_to_bits(value), 52u,
                                          11u, 1023, 32u);
}

mac68k_fp_u32 __fixunsdfsi(double value) {
  return (mac68k_fp_u32)mac68k_fix_unsigned(
      mac68k_double_to_bits(value), 52u, 11u, 1023, 32u);
}

mac68k_fp_s64 __fixdfdi(double value) {
  return mac68k_fix_signed(mac68k_double_to_bits(value), 52u, 11u, 1023, 64u);
}

mac68k_fp_u64 __fixunsdfdi(double value) {
  return mac68k_fix_unsigned(mac68k_double_to_bits(value), 52u, 11u, 1023,
                             64u);
}

double __extendsfdf2(float value) {
  mac68k_fp_u32 source = mac68k_float_to_bits(value);
  mac68k_fp_u64 sign = (mac68k_fp_u64)(source >> 31) << 63;
  mac68k_fp_u32 exponent = (source >> 23) & 0xffu;
  mac68k_fp_u32 fraction = source & 0x7fffffu;
  mac68k_fp_u64 result;

  if (exponent == 0u) {
    if (fraction == 0u)
      return mac68k_double_from_bits(sign);
    {
      unsigned int leading = 31u - (unsigned int)__clzsi2(fraction);
      int unbiased_exponent = (int)leading - 149;
      mac68k_fp_u64 significand =
          (mac68k_fp_u64)fraction << (52u - leading);
      result = sign |
               (mac68k_fp_u64)(unbiased_exponent + 1023) << 52 |
               (significand & 0x000fffffffffffffull);
    }
  } else if (exponent == 0xffu) {
    mac68k_fp_u64 payload = (mac68k_fp_u64)fraction << 29;
    if (fraction != 0u)
      payload |= (mac68k_fp_u64)1u << 51;
    result = sign | 0x7ff0000000000000ull | payload;
  } else {
    result = sign |
             (mac68k_fp_u64)((int)exponent - 127 + 1023) << 52 |
             (mac68k_fp_u64)fraction << 29;
  }
  return mac68k_double_from_bits(result);
}

float __truncdfsf2(double value) {
  const mac68k_fp_u64 fraction_mask = 0x000fffffffffffffull;
  const mac68k_fp_u64 round_mask = ((mac68k_fp_u64)1u << 29) - 1u;
  const mac68k_fp_u64 halfway = (mac68k_fp_u64)1u << 28;
  mac68k_fp_u64 source = mac68k_double_to_bits(value);
  mac68k_fp_u32 sign = (mac68k_fp_u32)(source >> 63) << 31;
  mac68k_fp_u64 source_exponent = (source >> 52) & 0x7ffu;
  mac68k_fp_u64 source_fraction = source & fraction_mask;
  int destination_candidate = (int)source_exponent - 1023 + 127;
  mac68k_fp_u32 destination_exponent;
  mac68k_fp_u32 destination_fraction;

  if (destination_candidate >= 1 && destination_candidate < 255) {
    mac68k_fp_u64 round_bits = source_fraction & round_mask;
    destination_exponent = (mac68k_fp_u32)destination_candidate;
    destination_fraction = (mac68k_fp_u32)(source_fraction >> 29);
    if (round_bits > halfway ||
        (round_bits == halfway && (destination_fraction & 1u) != 0u))
      ++destination_fraction;
    if (destination_fraction >= (1u << 23)) {
      ++destination_exponent;
      destination_fraction ^= 1u << 23;
    }
  } else if (source_exponent == 0x7ffu && source_fraction != 0u) {
    destination_exponent = 0xffu;
    destination_fraction = 1u << 22;
    destination_fraction |=
        (mac68k_fp_u32)((source_fraction &
                         (((mac68k_fp_u64)1u << 51) - 1u)) >>
                        29) &
        ((1u << 22) - 1u);
  } else if (source_exponent >= 1151u) {
    destination_exponent = 0xffu;
    destination_fraction = 0u;
  } else {
    mac68k_fp_u64 significand = source_fraction;
    int shift = 896 - (int)source_exponent;

    if (source_exponent != 0u) {
      significand |= (mac68k_fp_u64)1u << 52;
      ++shift;
    }

    if (shift > 52) {
      destination_exponent = 0u;
      destination_fraction = 0u;
    } else {
      mac68k_fp_u64 sticky =
          shift != 0 &&
          (significand << (64u - (unsigned int)shift)) != 0u;
      mac68k_fp_u64 denormal =
          (significand >> (unsigned int)shift) | sticky;
      mac68k_fp_u64 round_bits = denormal & round_mask;

      destination_exponent = 0u;
      destination_fraction = (mac68k_fp_u32)(denormal >> 29);
      if (round_bits > halfway ||
          (round_bits == halfway && (destination_fraction & 1u) != 0u))
        ++destination_fraction;
      if (destination_fraction >= (1u << 23)) {
        ++destination_exponent;
        destination_fraction ^= 1u << 23;
      }
    }
  }

  return mac68k_float_from_bits(sign | destination_exponent << 23 |
                                destination_fraction);
}

#if defined(__clang__)
#pragma clang optimize on
#endif
