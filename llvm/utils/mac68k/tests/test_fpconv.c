// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

#include "bitops.c"
#include "fpconv.c"

static uint32_t float_bits(float value) {
  uint32_t bits;
  memcpy(&bits, &value, sizeof(bits));
  return bits;
}

static uint64_t double_bits(double value) {
  uint64_t bits;
  memcpy(&bits, &value, sizeof(bits));
  return bits;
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

static uint64_t random_state = UINT64_C(0x123456789abcdef0);

static uint64_t next_random(void) {
  random_state ^= random_state << 7;
  random_state ^= random_state >> 9;
  random_state ^= random_state << 8;
  return random_state;
}

static void test_integer_to_float(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    int32_t signed_word = (int32_t)next_random();
    uint32_t unsigned_word = (uint32_t)next_random();
    int64_t signed_long = (int64_t)next_random();
    uint64_t unsigned_long = next_random();

    assert(float_bits(__floatsisf(signed_word)) ==
           float_bits((float)signed_word));
    assert(float_bits(__floatunsisf(unsigned_word)) ==
           float_bits((float)unsigned_word));
    assert(float_bits(__floatdisf(signed_long)) ==
           float_bits((float)signed_long));
    assert(float_bits(__floatundisf(unsigned_long)) ==
           float_bits((float)unsigned_long));

    assert(double_bits(__floatsidf(signed_word)) ==
           double_bits((double)signed_word));
    assert(double_bits(__floatunsidf(unsigned_word)) ==
           double_bits((double)unsigned_word));
    assert(double_bits(__floatdidf(signed_long)) ==
           double_bits((double)signed_long));
    assert(double_bits(__floatundidf(unsigned_long)) ==
           double_bits((double)unsigned_long));
  }
}

static void test_float_width_conversions(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    float single = float_from_bits((uint32_t)next_random());
    double wide = __extendsfdf2(single);
    double source = double_from_bits(next_random());
    float narrow = __truncdfsf2(source);

    if (isnan(single))
      assert(isnan(wide));
    else
      assert(double_bits(wide) == double_bits((double)single));

    if (isnan(source))
      assert(isnan(narrow));
    else
      assert(float_bits(narrow) == float_bits((float)source));
  }
}

static void test_float_to_integer(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    float single = float_from_bits((uint32_t)next_random());
    double wide = double_from_bits(next_random());

    if (isfinite(single)) {
      if (single >= -0x1p31f && single < 0x1p31f)
        assert(__fixsfsi(single) == (int32_t)single);
      if (single >= 0.0f && single < 0x1p32f)
        assert(__fixunssfsi(single) == (uint32_t)single);
      if (single >= -0x1p63f && single < 0x1p63f)
        assert(__fixsfdi(single) == (int64_t)single);
      if (single >= 0.0f && single < 0x1p64f)
        assert(__fixunssfdi(single) == (uint64_t)single);
    }

    if (isfinite(wide)) {
      if (wide >= -0x1p31 && wide < 0x1p31)
        assert(__fixdfsi(wide) == (int32_t)wide);
      if (wide >= 0.0 && wide < 0x1p32)
        assert(__fixunsdfsi(wide) == (uint32_t)wide);
      if (wide >= -0x1p63 && wide < 0x1p63)
        assert(__fixdfdi(wide) == (int64_t)wide);
      if (wide >= 0.0 && wide < 0x1p64)
        assert(__fixunsdfdi(wide) == (uint64_t)wide);
    }
  }

  assert(__fixsfsi(INFINITY) == INT32_MAX);
  assert(__fixsfsi(-INFINITY) == INT32_MIN);
  assert(__fixunssfsi(-1.0f) == 0u);
  assert(__fixdfdi(INFINITY) == INT64_MAX);
  assert(__fixdfdi(-INFINITY) == INT64_MIN);
  assert(__fixunsdfdi(INFINITY) == UINT64_MAX);
}

int main(void) {
  test_integer_to_float();
  test_float_width_conversions();
  test_float_to_integer();
  return 0;
}
