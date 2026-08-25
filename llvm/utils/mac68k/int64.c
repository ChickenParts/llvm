//===-- int64.c - 64-bit integer helpers for classic Mac 68K ----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// M68000 has no native 32-bit multiply/divide instructions and the LLVM M68k
// backend expands 64-bit arithmetic into compiler runtime calls. Keep these
// helpers self-contained: all arithmetic below is performed on 32-bit halves,
// so implementing one 64-bit helper never recursively requires another.
//
//===----------------------------------------------------------------------===//

/* Prevent an optimizing build from recombining the deliberately split word
 * operations into the very i64 operations implemented by this file. */
#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_u32;
typedef unsigned long long mac68k_u64;
typedef long long mac68k_s64;

struct mac68k_u64_words {
  mac68k_u32 high;
  mac68k_u32 low;
};

union mac68k_u64_parts {
  mac68k_u64 all;
#if __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
  struct mac68k_u64_words words;
#elif __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  struct {
    mac68k_u32 low;
    mac68k_u32 high;
  } words;
#else
#error "classic Mac 68K integer helpers require a known byte order"
#endif
};

static struct mac68k_u64_words mac68k_words_from_u64(mac68k_u64 value) {
  union mac68k_u64_parts parts;
  struct mac68k_u64_words result;

  parts.all = value;
  result.high = parts.words.high;
  result.low = parts.words.low;
  return result;
}

static mac68k_u64 mac68k_u64_from_words(struct mac68k_u64_words value) {
  union mac68k_u64_parts parts;

  parts.words.high = value.high;
  parts.words.low = value.low;
  return parts.all;
}

static struct mac68k_u64_words
mac68k_negate_words(struct mac68k_u64_words value) {
  struct mac68k_u64_words result;

  result.low = ~value.low + 1u;
  result.high = ~value.high + (result.low == 0u);
  return result;
}

static int mac68k_compare_unsigned_words(struct mac68k_u64_words left,
                                         struct mac68k_u64_words right) {
  if (left.high < right.high)
    return -1;
  if (left.high > right.high)
    return 1;
  if (left.low < right.low)
    return -1;
  if (left.low > right.low)
    return 1;
  return 0;
}

static int mac68k_compare_signed_words(struct mac68k_u64_words left,
                                       struct mac68k_u64_words right) {
  mac68k_u32 left_negative = left.high >> 31;
  mac68k_u32 right_negative = right.high >> 31;

  if (left_negative != right_negative)
    return left_negative != 0u ? -1 : 1;
  return mac68k_compare_unsigned_words(left, right);
}

static struct mac68k_u64_words
mac68k_subtract_words(struct mac68k_u64_words left,
                      struct mac68k_u64_words right) {
  struct mac68k_u64_words result;
  mac68k_u32 borrow = left.low < right.low;

  result.low = left.low - right.low;
  result.high = left.high - right.high - borrow;
  return result;
}

static struct mac68k_u64_words
mac68k_multiply_u32(mac68k_u32 left, mac68k_u32 right) {
  const mac68k_u32 mask = 0xffffu;
  mac68k_u32 left_low = left & mask;
  mac68k_u32 left_high = left >> 16;
  mac68k_u32 right_low = right & mask;
  mac68k_u32 right_high = right >> 16;
  mac68k_u32 product_low = left_low * right_low;
  mac68k_u32 product_left = left_high * right_low;
  mac68k_u32 product_right = left_low * right_high;
  mac68k_u32 middle =
      (product_low >> 16) + (product_left & mask) + (product_right & mask);
  struct mac68k_u64_words result;

  result.low = (product_low & mask) | (middle << 16);
  result.high = left_high * right_high + (product_left >> 16) +
                (product_right >> 16) + (middle >> 16);
  return result;
}

static mac68k_u32 mac68k_arithmetic_shift_right_u32(mac68k_u32 value,
                                                     unsigned int count) {
  mac68k_u32 result;

  if (count == 0u)
    return value;
  if (count >= 32u)
    return (value & 0x80000000u) != 0u ? 0xffffffffu : 0u;
  result = value >> count;
  if ((value & 0x80000000u) != 0u)
    result |= 0xffffffffu << (32u - count);
  return result;
}

mac68k_s64 __muldi3(mac68k_s64 left_value, mac68k_s64 right_value) {
  struct mac68k_u64_words left =
      mac68k_words_from_u64((mac68k_u64)left_value);
  struct mac68k_u64_words right =
      mac68k_words_from_u64((mac68k_u64)right_value);
  struct mac68k_u64_words result =
      mac68k_multiply_u32(left.low, right.low);

  result.high += left.high * right.low;
  result.high += left.low * right.high;
  return (mac68k_s64)mac68k_u64_from_words(result);
}

mac68k_u64 __udivmoddi4(mac68k_u64 numerator_value,
                         mac68k_u64 denominator_value,
                         mac68k_u64 *remainder_value) {
  struct mac68k_u64_words numerator =
      mac68k_words_from_u64(numerator_value);
  struct mac68k_u64_words denominator =
      mac68k_words_from_u64(denominator_value);
  struct mac68k_u64_words quotient = {0u, 0u};
  struct mac68k_u64_words remainder = {0u, 0u};
  unsigned int iteration;

  /* Division by zero is undefined in C. Match the bootstrap 32-bit helpers by
   * returning all-one quotient bits and the original numerator as remainder. */
  if ((denominator.high | denominator.low) == 0u) {
    quotient.high = 0xffffffffu;
    quotient.low = 0xffffffffu;
    if (remainder_value != 0)
      *remainder_value = numerator_value;
    return mac68k_u64_from_words(quotient);
  }

  for (iteration = 0; iteration != 64u; ++iteration) {
    mac68k_u32 next_bit = numerator.high >> 31;

    numerator.high = (numerator.high << 1) | (numerator.low >> 31);
    numerator.low <<= 1;
    remainder.high = (remainder.high << 1) | (remainder.low >> 31);
    remainder.low = (remainder.low << 1) | next_bit;
    quotient.high = (quotient.high << 1) | (quotient.low >> 31);
    quotient.low <<= 1;

    if (mac68k_compare_unsigned_words(remainder, denominator) >= 0) {
      remainder = mac68k_subtract_words(remainder, denominator);
      quotient.low |= 1u;
    }
  }

  if (remainder_value != 0)
    *remainder_value = mac68k_u64_from_words(remainder);
  return mac68k_u64_from_words(quotient);
}

mac68k_u64 __udivdi3(mac68k_u64 numerator, mac68k_u64 denominator) {
  return __udivmoddi4(numerator, denominator, (mac68k_u64 *)0);
}

mac68k_u64 __umoddi3(mac68k_u64 numerator, mac68k_u64 denominator) {
  mac68k_u64 remainder;
  (void)__udivmoddi4(numerator, denominator, &remainder);
  return remainder;
}

mac68k_s64 __divdi3(mac68k_s64 numerator_value,
                    mac68k_s64 denominator_value) {
  struct mac68k_u64_words numerator =
      mac68k_words_from_u64((mac68k_u64)numerator_value);
  struct mac68k_u64_words denominator =
      mac68k_words_from_u64((mac68k_u64)denominator_value);
  mac68k_u32 negative = (numerator.high ^ denominator.high) >> 31;
  struct mac68k_u64_words quotient;

  if ((numerator.high >> 31) != 0u)
    numerator = mac68k_negate_words(numerator);
  if ((denominator.high >> 31) != 0u)
    denominator = mac68k_negate_words(denominator);
  quotient = mac68k_words_from_u64(
      __udivmoddi4(mac68k_u64_from_words(numerator),
                   mac68k_u64_from_words(denominator), (mac68k_u64 *)0));
  if (negative != 0u)
    quotient = mac68k_negate_words(quotient);
  return (mac68k_s64)mac68k_u64_from_words(quotient);
}

mac68k_s64 __moddi3(mac68k_s64 numerator_value,
                    mac68k_s64 denominator_value) {
  struct mac68k_u64_words numerator =
      mac68k_words_from_u64((mac68k_u64)numerator_value);
  struct mac68k_u64_words denominator =
      mac68k_words_from_u64((mac68k_u64)denominator_value);
  mac68k_u32 negative = numerator.high >> 31;
  mac68k_u64 remainder_value;
  struct mac68k_u64_words remainder;

  if (negative != 0u)
    numerator = mac68k_negate_words(numerator);
  if ((denominator.high >> 31) != 0u)
    denominator = mac68k_negate_words(denominator);
  (void)__udivmoddi4(mac68k_u64_from_words(numerator),
                     mac68k_u64_from_words(denominator), &remainder_value);
  remainder = mac68k_words_from_u64(remainder_value);
  if (negative != 0u)
    remainder = mac68k_negate_words(remainder);
  return (mac68k_s64)mac68k_u64_from_words(remainder);
}

mac68k_s64 __negdi2(mac68k_s64 value) {
  return (mac68k_s64)mac68k_u64_from_words(
      mac68k_negate_words(mac68k_words_from_u64((mac68k_u64)value)));
}

mac68k_s64 __ashldi3(mac68k_s64 value, int count_value) {
  struct mac68k_u64_words input =
      mac68k_words_from_u64((mac68k_u64)value);
  struct mac68k_u64_words result = {0u, 0u};
  unsigned int count = (unsigned int)count_value;

  if (count == 0u)
    return value;
  if (count < 32u) {
    result.high = (input.high << count) | (input.low >> (32u - count));
    result.low = input.low << count;
  } else if (count < 64u) {
    result.high = input.low << (count - 32u);
  }
  return (mac68k_s64)mac68k_u64_from_words(result);
}

mac68k_u64 __lshrdi3(mac68k_u64 value, int count_value) {
  struct mac68k_u64_words input = mac68k_words_from_u64(value);
  struct mac68k_u64_words result = {0u, 0u};
  unsigned int count = (unsigned int)count_value;

  if (count == 0u)
    return value;
  if (count < 32u) {
    result.low = (input.low >> count) | (input.high << (32u - count));
    result.high = input.high >> count;
  } else if (count < 64u) {
    result.low = input.high >> (count - 32u);
  }
  return mac68k_u64_from_words(result);
}

mac68k_s64 __ashrdi3(mac68k_s64 value, int count_value) {
  struct mac68k_u64_words input =
      mac68k_words_from_u64((mac68k_u64)value);
  mac68k_u32 fill =
      (input.high & 0x80000000u) != 0u ? 0xffffffffu : 0u;
  struct mac68k_u64_words result = {fill, fill};
  unsigned int count = (unsigned int)count_value;

  if (count == 0u)
    return value;
  if (count < 32u) {
    result.low = (input.low >> count) | (input.high << (32u - count));
    result.high = mac68k_arithmetic_shift_right_u32(input.high, count);
  } else if (count < 64u) {
    result.low = mac68k_arithmetic_shift_right_u32(input.high, count - 32u);
  }
  return (mac68k_s64)mac68k_u64_from_words(result);
}

int __ucmpdi2(mac68k_u64 left, mac68k_u64 right) {
  return mac68k_compare_unsigned_words(mac68k_words_from_u64(left),
                                       mac68k_words_from_u64(right)) +
         1;
}

int __cmpdi2(mac68k_s64 left, mac68k_s64 right) {
  return mac68k_compare_signed_words(
             mac68k_words_from_u64((mac68k_u64)left),
             mac68k_words_from_u64((mac68k_u64)right)) +
         1;
}

#if defined(__clang__)
#pragma clang optimize on
#endif
