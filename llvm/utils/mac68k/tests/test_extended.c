// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <assert.h>
#include <float.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

#include "bitops.c"
#define MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION
#include "__mac68k_extended_runtime.h"
#undef MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION

struct extended_words {
  uint16_t sign_exponent;
  uint64_t significand;
};

static uint16_t load_be16(const unsigned char *bytes) {
  return (uint16_t)((uint16_t)bytes[0] << 8) | bytes[1];
}

static uint64_t load_be64(const unsigned char *bytes) {
  uint64_t result = 0;
  for (unsigned int index = 0; index != 8; ++index)
    result = (result << 8) | bytes[index];
  return result;
}

static void store_be16(unsigned char *bytes, uint16_t value) {
  bytes[0] = (unsigned char)(value >> 8);
  bytes[1] = (unsigned char)value;
}

static void store_be64(unsigned char *bytes, uint64_t value) {
  for (unsigned int index = 0; index != 8; ++index)
    bytes[index] = (unsigned char)(value >> (56u - index * 8u));
}

static void make_extended(unsigned char *bytes, uint16_t sign_exponent,
                          uint64_t significand) {
  store_be16(bytes, sign_exponent);
  store_be64(bytes + 2, significand);
}

static struct extended_words convert_float_bits(uint32_t bits) {
  unsigned char bytes[10];
  struct extended_words result;
  __mac68k_float_bits_to_extended(bytes, bits);
  result.sign_exponent = load_be16(bytes);
  result.significand = load_be64(bytes + 2);
  return result;
}

static struct extended_words convert_double_bits(uint64_t bits) {
  unsigned char bytes[10];
  struct extended_words result;
  __mac68k_double_bits_to_extended(bytes, (uint32_t)(bits >> 32),
                                   (uint32_t)bits);
  result.sign_exponent = load_be16(bytes);
  result.significand = load_be64(bytes + 2);
  return result;
}

static uint32_t narrow_float(struct extended_words value) {
  unsigned char bytes[10];
  make_extended(bytes, value.sign_exponent, value.significand);
  return __mac68k_extended_to_float_bits(bytes);
}

static uint64_t narrow_double(struct extended_words value) {
  unsigned char bytes[10];
  uint32_t high;
  uint32_t low;
  make_extended(bytes, value.sign_exponent, value.significand);
  __mac68k_extended_to_double_bits(bytes, &high, &low);
  return ((uint64_t)high << 32) | low;
}

static float float_from_bits(uint32_t bits) {
  float value;
  memcpy(&value, &bits, sizeof(value));
  return value;
}

static double double_from_bits(uint64_t bits) {
  double value;
  memcpy(&value, &bits, sizeof(value));
  return value;
}

#if LDBL_MANT_DIG >= 64 && LDBL_MAX_EXP >= 16384
static struct extended_words reference_finite(long double value) {
  struct extended_words result;
  int exponent;
  long double fraction;

  result.sign_exponent = signbit(value) ? 0x8000u : 0u;
  if (value == 0.0L) {
    result.significand = 0;
    return result;
  }

  fraction = frexpl(fabsl(value), &exponent);
  result.sign_exponent |= (uint16_t)(exponent - 1 + 16383);
  result.significand = (uint64_t)ldexpl(fraction, 64);
  return result;
}

static void assert_finite_equal(struct extended_words actual,
                                long double value) {
  struct extended_words expected = reference_finite(value);
  assert(actual.sign_exponent == expected.sign_exponent);
  assert(actual.significand == expected.significand);
}
#endif

static uint64_t random_state = UINT64_C(0xd1b54a32d192ed03);

static uint64_t next_random(void) {
  random_state ^= random_state << 7;
  random_state ^= random_state >> 9;
  random_state ^= random_state << 8;
  return random_state;
}

static void test_known_float_encodings(void) {
  struct extended_words value;

  value = convert_float_bits(UINT32_C(0x00000000));
  assert(value.sign_exponent == 0x0000u && value.significand == 0u);
  value = convert_float_bits(UINT32_C(0x80000000));
  assert(value.sign_exponent == 0x8000u && value.significand == 0u);
  value = convert_float_bits(UINT32_C(0x3f800000));
  assert(value.sign_exponent == 0x3fffu);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_float_bits(UINT32_C(0xc0200000));
  assert(value.sign_exponent == 0xc000u);
  assert(value.significand == UINT64_C(0xa000000000000000));
  value = convert_float_bits(UINT32_C(0x00000001));
  assert(value.sign_exponent == 0x3f6au);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_float_bits(UINT32_C(0x7f800000));
  assert(value.sign_exponent == 0x7fffu);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_float_bits(UINT32_C(0x7fc12345));
  assert(value.sign_exponent == 0x7fffu);
  assert(value.significand ==
         (UINT64_C(0x8000000000000000) |
          (UINT64_C(0x00412345) << 40)));
}

static void test_known_double_encodings(void) {
  struct extended_words value;

  value = convert_double_bits(UINT64_C(0x0000000000000000));
  assert(value.sign_exponent == 0x0000u && value.significand == 0u);
  value = convert_double_bits(UINT64_C(0x8000000000000000));
  assert(value.sign_exponent == 0x8000u && value.significand == 0u);
  value = convert_double_bits(UINT64_C(0x3ff0000000000000));
  assert(value.sign_exponent == 0x3fffu);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_double_bits(UINT64_C(0xc004000000000000));
  assert(value.sign_exponent == 0xc000u);
  assert(value.significand == UINT64_C(0xa000000000000000));
  value = convert_double_bits(UINT64_C(0x0000000000000001));
  assert(value.sign_exponent == 0x3bcdu);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_double_bits(UINT64_C(0x7ff0000000000000));
  assert(value.sign_exponent == 0x7fffu);
  assert(value.significand == UINT64_C(0x8000000000000000));
  value = convert_double_bits(UINT64_C(0x7ff8123456789abc));
  assert(value.sign_exponent == 0x7fffu);
  assert(value.significand ==
         (UINT64_C(0x8000000000000000) |
          (UINT64_C(0x0008123456789abc) << 11)));
}

static void test_known_narrowing(void) {
  struct extended_words value;

  value = (struct extended_words){0x0000u, 0u};
  assert(narrow_float(value) == UINT32_C(0x00000000));
  assert(narrow_double(value) == UINT64_C(0x0000000000000000));
  value = (struct extended_words){0x8000u, 0u};
  assert(narrow_float(value) == UINT32_C(0x80000000));
  assert(narrow_double(value) == UINT64_C(0x8000000000000000));
  value = (struct extended_words){0x3fffu,
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_float(value) == UINT32_C(0x3f800000));
  assert(narrow_double(value) == UINT64_C(0x3ff0000000000000));
  value = (struct extended_words){0x7fffu,
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_float(value) == UINT32_C(0x7f800000));
  assert(narrow_double(value) == UINT64_C(0x7ff0000000000000));
  value = (struct extended_words){0xffffu,
                                  UINT64_C(0xc123456789abcdef)};
  assert(narrow_float(value) == UINT32_C(0xffc12345));
  assert(narrow_double(value) == UINT64_C(0xfff82468acf13579));
}

static void test_round_to_nearest_even(void) {
  struct extended_words value;

  // Float has 24 bits of precision. At one, bit 39 of the Extended
  // significand is exactly halfway between adjacent Float values.
  value = (struct extended_words){0x3fffu,
                                  UINT64_C(0x8000008000000000)};
  assert(narrow_float(value) == UINT32_C(0x3f800000));
  value.significand = UINT64_C(0x8000008000000001);
  assert(narrow_float(value) == UINT32_C(0x3f800001));
  value.significand = UINT64_C(0x8000018000000000);
  assert(narrow_float(value) == UINT32_C(0x3f800002));

  // Double has 53 bits of precision, leaving eleven Extended significand bits
  // to round away.
  value.significand = UINT64_C(0x8000000000000400);
  assert(narrow_double(value) == UINT64_C(0x3ff0000000000000));
  value.significand = UINT64_C(0x8000000000000401);
  assert(narrow_double(value) == UINT64_C(0x3ff0000000000001));
  value.significand = UINT64_C(0x8000000000000c00);
  assert(narrow_double(value) == UINT64_C(0x3ff0000000000002));
}

static void test_narrowing_boundaries(void) {
  struct extended_words value;

  value = (struct extended_words){(uint16_t)(16383 - 126),
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_float(value) == UINT32_C(0x00800000));
  value = (struct extended_words){(uint16_t)(16383 - 127),
                                  UINT64_C(0xfffffe0000000000)};
  assert(narrow_float(value) == UINT32_C(0x007fffff));
  value = (struct extended_words){(uint16_t)(16383 - 150),
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_float(value) == UINT32_C(0x00000000));
  value.significand = UINT64_C(0x8000000000000001);
  assert(narrow_float(value) == UINT32_C(0x00000001));
  value = (struct extended_words){(uint16_t)(16383 + 127),
                                  UINT64_C(0xffffff7fffffffff)};
  assert(narrow_float(value) == UINT32_C(0x7f7fffff));
  value.significand = UINT64_C(0xffffff8000000000);
  assert(narrow_float(value) == UINT32_C(0x7f800000));

  value = (struct extended_words){(uint16_t)(16383 - 1022),
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_double(value) == UINT64_C(0x0010000000000000));
  value = (struct extended_words){(uint16_t)(16383 - 1075),
                                  UINT64_C(0x8000000000000000)};
  assert(narrow_double(value) == UINT64_C(0x0000000000000000));
  value.significand = UINT64_C(0x8000000000000001);
  assert(narrow_double(value) == UINT64_C(0x0000000000000001));
}

static void test_exact_round_trips(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    uint32_t single_bits = (uint32_t)next_random();
    uint64_t double_bits = next_random();
    struct extended_words single_extended = convert_float_bits(single_bits);
    struct extended_words double_extended = convert_double_bits(double_bits);

    assert(narrow_float(single_extended) == single_bits);
    assert(narrow_double(double_extended) == double_bits);
  }
}

#if LDBL_MANT_DIG >= 64 && LDBL_MAX_EXP >= 16384
static void test_random_exact_widening(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    uint32_t single_bits = (uint32_t)next_random();
    uint64_t double_bits = next_random();
    float single = float_from_bits(single_bits);
    double wide = double_from_bits(double_bits);
    struct extended_words single_extended = convert_float_bits(single_bits);
    struct extended_words double_extended = convert_double_bits(double_bits);

    if (isfinite(single)) {
      assert_finite_equal(single_extended, (long double)single);
    } else {
      assert((single_extended.sign_exponent & 0x7fffu) == 0x7fffu);
      assert((single_extended.significand >> 63) == 1u);
      if (isnan(single))
        assert((single_extended.significand << 1) != 0u);
    }

    if (isfinite(wide)) {
      assert_finite_equal(double_extended, (long double)wide);
    } else {
      assert((double_extended.sign_exponent & 0x7fffu) == 0x7fffu);
      assert((double_extended.significand >> 63) == 1u);
      if (isnan(wide))
        assert((double_extended.significand << 1) != 0u);
    }
  }
}
#endif

int main(void) {
  test_known_float_encodings();
  test_known_double_encodings();
  test_known_narrowing();
  test_round_to_nearest_even();
  test_narrowing_boundaries();
  test_exact_round_trips();
#if LDBL_MANT_DIG >= 64 && LDBL_MAX_EXP >= 16384
  test_random_exact_widening();
#endif
  return 0;
}
