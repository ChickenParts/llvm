//===-- bitops.c - Bit operation helpers for classic Mac 68K ----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// M68000 lacks count-leading-zero, count-trailing-zero, population-count, and
// byte-swap instructions. Keep these compiler-runtime entry points purely in
// terms of 32-bit integer operations so they cannot recursively lower to the
// functions they implement.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_bit_u32;
typedef unsigned long long mac68k_bit_u64;

struct mac68k_bit_words {
  mac68k_bit_u32 high;
  mac68k_bit_u32 low;
};

union mac68k_bit_parts {
  mac68k_bit_u64 all;
#if __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
  struct mac68k_bit_words words;
#elif __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  struct {
    mac68k_bit_u32 low;
    mac68k_bit_u32 high;
  } words;
#else
#error "classic Mac 68K bit helpers require a known byte order"
#endif
};

static struct mac68k_bit_words
mac68k_bit_words_from_u64(mac68k_bit_u64 value) {
  union mac68k_bit_parts parts;
  struct mac68k_bit_words result;

  parts.all = value;
  result.high = parts.words.high;
  result.low = parts.words.low;
  return result;
}

static mac68k_bit_u64
mac68k_bit_u64_from_words(struct mac68k_bit_words value) {
  union mac68k_bit_parts parts;

  parts.words.high = value.high;
  parts.words.low = value.low;
  return parts.all;
}

int __clzsi2(mac68k_bit_u32 value) {
  int count = 0;

  if (value == 0u)
    return 32;
  while ((value & 0x80000000u) == 0u) {
    value <<= 1;
    ++count;
  }
  return count;
}

int __ctzsi2(mac68k_bit_u32 value) {
  int count = 0;

  if (value == 0u)
    return 32;
  while ((value & 1u) == 0u) {
    value >>= 1;
    ++count;
  }
  return count;
}

int __popcountsi2(mac68k_bit_u32 value) {
  int count = 0;

  while (value != 0u) {
    value &= value - 1u;
    ++count;
  }
  return count;
}

int __paritysi2(mac68k_bit_u32 value) {
  return __popcountsi2(value) & 1;
}

int __ffssi2(mac68k_bit_u32 value) {
  return value == 0u ? 0 : __ctzsi2(value) + 1;
}

int __clzdi2(mac68k_bit_u64 value) {
  struct mac68k_bit_words words = mac68k_bit_words_from_u64(value);

  if (words.high != 0u)
    return __clzsi2(words.high);
  return 32 + __clzsi2(words.low);
}

int __ctzdi2(mac68k_bit_u64 value) {
  struct mac68k_bit_words words = mac68k_bit_words_from_u64(value);

  if (words.low != 0u)
    return __ctzsi2(words.low);
  return 32 + __ctzsi2(words.high);
}

int __popcountdi2(mac68k_bit_u64 value) {
  struct mac68k_bit_words words = mac68k_bit_words_from_u64(value);

  return __popcountsi2(words.high) + __popcountsi2(words.low);
}

int __paritydi2(mac68k_bit_u64 value) {
  return __popcountdi2(value) & 1;
}

int __ffsdi2(mac68k_bit_u64 value) {
  return value == 0u ? 0 : __ctzdi2(value) + 1;
}

mac68k_bit_u32 __bswapsi2(mac68k_bit_u32 value) {
  return ((value & 0x000000ffu) << 24) |
         ((value & 0x0000ff00u) << 8) |
         ((value & 0x00ff0000u) >> 8) |
         ((value & 0xff000000u) >> 24);
}

mac68k_bit_u64 __bswapdi2(mac68k_bit_u64 value) {
  struct mac68k_bit_words input = mac68k_bit_words_from_u64(value);
  struct mac68k_bit_words result;

  result.high = __bswapsi2(input.low);
  result.low = __bswapsi2(input.high);
  return mac68k_bit_u64_from_words(result);
}

#if defined(__clang__)
#pragma clang optimize on
#endif
