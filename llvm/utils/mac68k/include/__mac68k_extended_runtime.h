//===-- __mac68k_extended_runtime.h - SANE conversion helpers ---*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Internal runtime entry points used by generated classic Macintosh Toolbox
// bridges and native Pascal call lowering. They accept and return integer bit
// patterns so calls never depend on a floating-point C calling convention.
// Defining MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION emits the integer-only
// implementation.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_MAC68K_EXTENDED_RUNTIME_H
#define LLVM_MAC68K_EXTENDED_RUNTIME_H

typedef __UINT8_TYPE__ mac68k_extended_u8;
typedef __UINT16_TYPE__ mac68k_extended_u16;
typedef __UINT32_TYPE__ mac68k_extended_u32;
typedef unsigned long long mac68k_extended_u64;

void __mac68k_float_bits_to_extended(void *destination,
                                     mac68k_extended_u32 bits);
void __mac68k_double_bits_to_extended(void *destination,
                                      mac68k_extended_u32 high,
                                      mac68k_extended_u32 low);
mac68k_extended_u32 __mac68k_extended_to_float_bits(const void *source);
void __mac68k_extended_to_double_bits(const void *source,
                                      mac68k_extended_u32 *high,
                                      mac68k_extended_u32 *low);

#ifdef MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION

_Static_assert(sizeof(mac68k_extended_u8) == 1,
               "classic Mac Extended conversion requires 8-bit bytes");
_Static_assert(sizeof(mac68k_extended_u16) == 2,
               "classic Mac Extended conversion requires 16-bit words");
_Static_assert(sizeof(mac68k_extended_u32) == 4,
               "classic Mac Extended conversion requires 32-bit longs");
_Static_assert(sizeof(mac68k_extended_u64) == 8,
               "classic Mac Extended conversion requires 64-bit integers");

int __clzdi2(mac68k_extended_u64 value);

static void mac68k_store_extended(mac68k_extended_u8 *destination,
                                  mac68k_extended_u16 sign_exponent,
                                  mac68k_extended_u64 significand) {
  destination[0] = (mac68k_extended_u8)(sign_exponent >> 8);
  destination[1] = (mac68k_extended_u8)sign_exponent;
  destination[2] = (mac68k_extended_u8)(significand >> 56);
  destination[3] = (mac68k_extended_u8)(significand >> 48);
  destination[4] = (mac68k_extended_u8)(significand >> 40);
  destination[5] = (mac68k_extended_u8)(significand >> 32);
  destination[6] = (mac68k_extended_u8)(significand >> 24);
  destination[7] = (mac68k_extended_u8)(significand >> 16);
  destination[8] = (mac68k_extended_u8)(significand >> 8);
  destination[9] = (mac68k_extended_u8)significand;
}

static mac68k_extended_u16
mac68k_load_extended_sign_exponent(const mac68k_extended_u8 *source) {
  return (mac68k_extended_u16)((mac68k_extended_u16)source[0] << 8) |
         source[1];
}

static mac68k_extended_u64
mac68k_load_extended_significand(const mac68k_extended_u8 *source) {
  mac68k_extended_u64 value = 0;
  unsigned int index;

  for (index = 0; index != 8u; ++index)
    value = (value << 8) | source[index];
  return value;
}

static mac68k_extended_u64
mac68k_round_shift_right(mac68k_extended_u64 value, unsigned int shift) {
  mac68k_extended_u64 truncated;
  mac68k_extended_u64 remainder;
  mac68k_extended_u64 halfway;

  if (shift == 0u)
    return value;
  if (shift > 64u)
    return 0u;
  if (shift == 64u) {
    halfway = (mac68k_extended_u64)1u << 63;
    return value > halfway ? 1u : 0u;
  }

  truncated = value >> shift;
  remainder = value & (((mac68k_extended_u64)1u << shift) - 1u);
  halfway = (mac68k_extended_u64)1u << (shift - 1u);
  if (remainder > halfway ||
      (remainder == halfway && (truncated & 1u) != 0u))
    ++truncated;
  return truncated;
}

static mac68k_extended_u64 mac68k_extended_to_binary(
    const mac68k_extended_u8 *source, unsigned int fraction_bits,
    unsigned int exponent_bits, unsigned int exponent_bias) {
  const mac68k_extended_u16 sign_exponent =
      mac68k_load_extended_sign_exponent(source);
  mac68k_extended_u64 significand =
      mac68k_load_extended_significand(source + 2);
  const unsigned int sign = sign_exponent >> 15;
  const unsigned int raw_exponent = sign_exponent & 0x7fffu;
  const unsigned int precision = fraction_bits + 1u;
  const int minimum_exponent = 1 - (int)exponent_bias;
  const int maximum_exponent = (int)exponent_bias;
  const mac68k_extended_u64 exponent_all_ones =
      ((mac68k_extended_u64)1u << exponent_bits) - 1u;
  const mac68k_extended_u64 sign_bit =
      (mac68k_extended_u64)sign << (fraction_bits + exponent_bits);
  mac68k_extended_u64 fraction;
  mac68k_extended_u64 rounded;
  unsigned int leading;
  unsigned int normalization_shift;
  unsigned int discarded_bits;
  int exponent;

  if (raw_exponent == 0x7fffu) {
    fraction = 0u;
    if (significand != ((mac68k_extended_u64)1u << 63)) {
      // Drop the explicit integer bit and preserve the high payload and
      // quiet/signaling bit. A payload that exists only below the target's
      // precision still becomes a nonzero NaN rather than infinity.
      fraction =
          (significand & ((mac68k_extended_u64)0x7fffffffffffffffULL)) >>
          (63u - fraction_bits);
      if (fraction == 0u)
        fraction = 1u;
    }
    return sign_bit | (exponent_all_ones << fraction_bits) | fraction;
  }

  if (significand == 0u)
    return sign_bit;

  exponent = raw_exponent != 0u ? (int)raw_exponent - 16383 : 1 - 16383;
  leading = 63u - (unsigned int)__clzdi2(significand);
  normalization_shift = 63u - leading;
  significand <<= normalization_shift;
  exponent -= (int)normalization_shift;

  if (exponent > maximum_exponent)
    return sign_bit | (exponent_all_ones << fraction_bits);

  if (exponent >= minimum_exponent) {
    discarded_bits = 64u - precision;
    rounded = mac68k_round_shift_right(significand, discarded_bits);
    if (rounded == ((mac68k_extended_u64)1u << precision)) {
      rounded >>= 1;
      if (++exponent > maximum_exponent)
        return sign_bit | (exponent_all_ones << fraction_bits);
    }
    fraction = rounded &
               (((mac68k_extended_u64)1u << fraction_bits) - 1u);
    return sign_bit |
           ((mac68k_extended_u64)(exponent + (int)exponent_bias)
            << fraction_bits) |
           fraction;
  }

  discarded_bits =
      (64u - precision) + (unsigned int)(minimum_exponent - exponent);
  fraction = mac68k_round_shift_right(significand, discarded_bits);
  if (fraction == ((mac68k_extended_u64)1u << fraction_bits)) {
    // Rounding the largest subnormal can produce the smallest normal.
    return sign_bit | ((mac68k_extended_u64)1u << fraction_bits);
  }
  return sign_bit | fraction;
}

static void mac68k_binary_to_extended(
    mac68k_extended_u8 *destination, unsigned int sign,
    unsigned int raw_exponent, mac68k_extended_u64 fraction,
    unsigned int fraction_bits, unsigned int exponent_bias,
    unsigned int maximum_exponent) {
  const mac68k_extended_u16 sign_word =
      (mac68k_extended_u16)(sign != 0u ? 0x8000u : 0u);
  mac68k_extended_u16 sign_exponent;
  mac68k_extended_u64 significand;

  if (raw_exponent == 0u) {
    if (fraction == 0u) {
      mac68k_store_extended(destination, sign_word, 0u);
      return;
    }

    // Widen a source subnormal exactly. Its highest set bit becomes the
    // explicit Extended integer bit and its exponent is translated without
    // rounding because Extended has more significand precision.
    unsigned int leading = 63u - (unsigned int)__clzdi2(fraction);
    int unbiased_exponent =
        (int)leading + 1 - (int)exponent_bias - (int)fraction_bits;
    sign_exponent = (mac68k_extended_u16)(
        sign_word | (mac68k_extended_u16)(unbiased_exponent + 16383));
    significand = fraction << (63u - leading);
    mac68k_store_extended(destination, sign_exponent, significand);
    return;
  }

  if (raw_exponent == maximum_exponent) {
    // Infinity has only the explicit integer bit. For a NaN, preserve every
    // payload and quiet/signaling bit in the high end of the wider fraction.
    significand = ((mac68k_extended_u64)1u << 63) |
                  (fraction << (63u - fraction_bits));
    mac68k_store_extended(destination,
                          (mac68k_extended_u16)(sign_word | 0x7fffu),
                          significand);
    return;
  }

  sign_exponent = (mac68k_extended_u16)(
      sign_word |
      (mac68k_extended_u16)((int)raw_exponent - (int)exponent_bias + 16383));
  significand = ((mac68k_extended_u64)1u << 63) |
                (fraction << (63u - fraction_bits));
  mac68k_store_extended(destination, sign_exponent, significand);
}

void __mac68k_float_bits_to_extended(void *destination,
                                     mac68k_extended_u32 bits) {
  mac68k_binary_to_extended(
      (mac68k_extended_u8 *)destination, bits >> 31, (bits >> 23) & 0xffu,
      bits & 0x007fffffu, 23u, 127u, 0xffu);
}

void __mac68k_double_bits_to_extended(void *destination,
                                      mac68k_extended_u32 high,
                                      mac68k_extended_u32 low) {
  mac68k_extended_u64 fraction =
      ((mac68k_extended_u64)(high & 0x000fffffu) << 32) | low;
  mac68k_binary_to_extended((mac68k_extended_u8 *)destination, high >> 31,
                            (high >> 20) & 0x7ffu, fraction, 52u, 1023u,
                            0x7ffu);
}

mac68k_extended_u32 __mac68k_extended_to_float_bits(const void *source) {
  return (mac68k_extended_u32)mac68k_extended_to_binary(
      (const mac68k_extended_u8 *)source, 23u, 8u, 127u);
}

void __mac68k_extended_to_double_bits(const void *source,
                                      mac68k_extended_u32 *high,
                                      mac68k_extended_u32 *low) {
  mac68k_extended_u64 bits = mac68k_extended_to_binary(
      (const mac68k_extended_u8 *)source, 52u, 11u, 1023u);
  *high = (mac68k_extended_u32)(bits >> 32);
  *low = (mac68k_extended_u32)bits;
}

#endif // MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION
#endif // LLVM_MAC68K_EXTENDED_RUNTIME_H
