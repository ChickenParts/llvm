//===-- __mac68k_extended_runtime.h - SANE widening helpers -----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Internal runtime entry points used by generated classic Macintosh Toolbox
// bridges. They accept integer bit patterns so bridge calls never depend on a
// floating-point C calling convention. Defining
// MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION emits the integer-only implementation.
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

#endif // MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION
#endif // LLVM_MAC68K_EXTENDED_RUNTIME_H
