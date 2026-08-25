// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

#include "fpcompare.c"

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

static uint64_t random_state = UINT64_C(0xbadc0ffee0ddf00d);

static uint64_t next_random(void) {
  random_state ^= random_state << 7;
  random_state ^= random_state >> 9;
  random_state ^= random_state << 8;
  return random_state;
}

static int ordered_compare_float(float left, float right) {
  if (left < right)
    return -1;
  if (left > right)
    return 1;
  return 0;
}

static int ordered_compare_double(double left, double right) {
  if (left < right)
    return -1;
  if (left > right)
    return 1;
  return 0;
}

static void test_float_comparisons(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    float left = float_from_bits((uint32_t)next_random());
    float right = float_from_bits((uint32_t)next_random());
    int unordered = isnan(left) || isnan(right);
    int ordered = ordered_compare_float(left, right);

    assert(__unordsf2(left, right) == unordered);
    assert(__lesf2(left, right) == (unordered ? 1 : ordered));
    assert(__gesf2(left, right) == (unordered ? -1 : ordered));
    assert(__eqsf2(left, right) == __lesf2(left, right));
    assert(__nesf2(left, right) == __lesf2(left, right));
    assert(__ltsf2(left, right) == __lesf2(left, right));
    assert(__gtsf2(left, right) == __gesf2(left, right));
    assert(__cmpsf2(left, right) == __lesf2(left, right));
  }

  assert(__lesf2(0.0f, -0.0f) == 0);
  assert(__gesf2(-0.0f, 0.0f) == 0);
  assert(__lesf2(-INFINITY, INFINITY) == -1);
  assert(__gesf2(INFINITY, -INFINITY) == 1);
}

static void test_double_comparisons(void) {
  for (unsigned int index = 0; index != 100000u; ++index) {
    double left = double_from_bits(next_random());
    double right = double_from_bits(next_random());
    int unordered = isnan(left) || isnan(right);
    int ordered = ordered_compare_double(left, right);

    assert(__unorddf2(left, right) == unordered);
    assert(__ledf2(left, right) == (unordered ? 1 : ordered));
    assert(__gedf2(left, right) == (unordered ? -1 : ordered));
    assert(__eqdf2(left, right) == __ledf2(left, right));
    assert(__nedf2(left, right) == __ledf2(left, right));
    assert(__ltdf2(left, right) == __ledf2(left, right));
    assert(__gtdf2(left, right) == __gedf2(left, right));
    assert(__cmpdf2(left, right) == __ledf2(left, right));
  }

  assert(__ledf2(0.0, -0.0) == 0);
  assert(__gedf2(-0.0, 0.0) == 0);
  assert(__ledf2(-INFINITY, INFINITY) == -1);
  assert(__gedf2(INFINITY, -INFINITY) == 1);
}

int main(void) {
  test_float_comparisons();
  test_double_comparisons();
  return 0;
}
