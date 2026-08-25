// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "fparith.c"

static uint64_t random_state = UINT64_C(0xd1cebeef12345678);

static uint64_t next_random(void) {
  random_state ^= random_state << 7;
  random_state ^= random_state >> 9;
  random_state ^= random_state << 8;
  return random_state;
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

static int single_is_nan(uint32_t bits) {
  return (bits & UINT32_C(0x7fffffff)) > UINT32_C(0x7f800000);
}

static int double_is_nan(uint64_t bits) {
  return (bits & UINT64_C(0x7fffffffffffffff)) >
         UINT64_C(0x7ff0000000000000);
}

static int check_single_result(const char *operation, uint32_t left,
                               uint32_t right, uint32_t actual,
                               uint32_t expected) {
  if (single_is_nan(expected)) {
    if (single_is_nan(actual))
      return 0;
  } else if (actual == expected) {
    return 0;
  }

  fprintf(stderr,
          "%s mismatch: %08x, %08x -> %08x; expected %08x\n",
          operation, left, right, actual, expected);
  return 1;
}

static int check_double_result(const char *operation, uint64_t left,
                               uint64_t right, uint64_t actual,
                               uint64_t expected) {
  if (double_is_nan(expected)) {
    if (double_is_nan(actual))
      return 0;
  } else if (actual == expected) {
    return 0;
  }

  fprintf(stderr,
          "%s mismatch: %016llx, %016llx -> %016llx; expected %016llx\n",
          operation, (unsigned long long)left, (unsigned long long)right,
          (unsigned long long)actual, (unsigned long long)expected);
  return 1;
}

static int check_single_pair(uint32_t left_bits, uint32_t right_bits) {
  float left = float_from_bits(left_bits);
  float right = float_from_bits(right_bits);
  volatile float volatile_left = left;
  volatile float volatile_right = right;

  if (check_single_result("__addsf3", left_bits, right_bits,
                          float_bits(__addsf3(left, right)),
                          float_bits(volatile_left + volatile_right)) ||
      check_single_result("__subsf3", left_bits, right_bits,
                          float_bits(__subsf3(left, right)),
                          float_bits(volatile_left - volatile_right)) ||
      check_single_result("__mulsf3", left_bits, right_bits,
                          float_bits(__mulsf3(left, right)),
                          float_bits(volatile_left * volatile_right)) ||
      check_single_result("__divsf3", left_bits, right_bits,
                          float_bits(__divsf3(left, right)),
                          float_bits(volatile_left / volatile_right)))
    return 1;
  return 0;
}

static int check_double_pair(uint64_t left_bits, uint64_t right_bits) {
  double left = double_from_bits(left_bits);
  double right = double_from_bits(right_bits);
  volatile double volatile_left = left;
  volatile double volatile_right = right;

  if (check_double_result("__adddf3", left_bits, right_bits,
                          double_bits(__adddf3(left, right)),
                          double_bits(volatile_left + volatile_right)) ||
      check_double_result("__subdf3", left_bits, right_bits,
                          double_bits(__subdf3(left, right)),
                          double_bits(volatile_left - volatile_right)) ||
      check_double_result("__muldf3", left_bits, right_bits,
                          double_bits(__muldf3(left, right)),
                          double_bits(volatile_left * volatile_right)) ||
      check_double_result("__divdf3", left_bits, right_bits,
                          double_bits(__divdf3(left, right)),
                          double_bits(volatile_left / volatile_right)))
    return 1;
  return 0;
}

int main(void) {
  static const uint32_t single_edges[] = {
      UINT32_C(0x00000000), UINT32_C(0x80000000),
      UINT32_C(0x00000001), UINT32_C(0x007fffff),
      UINT32_C(0x00800000), UINT32_C(0x00800001),
      UINT32_C(0x3f000000), UINT32_C(0x3f800000),
      UINT32_C(0x3f800001), UINT32_C(0x40000000),
      UINT32_C(0x7f7fffff), UINT32_C(0xff7fffff),
      UINT32_C(0x7f800000), UINT32_C(0xff800000),
      UINT32_C(0x7fc00000), UINT32_C(0x7f800001),
  };
  static const uint64_t double_edges[] = {
      UINT64_C(0x0000000000000000), UINT64_C(0x8000000000000000),
      UINT64_C(0x0000000000000001), UINT64_C(0x000fffffffffffff),
      UINT64_C(0x0010000000000000), UINT64_C(0x0010000000000001),
      UINT64_C(0x3fe0000000000000), UINT64_C(0x3ff0000000000000),
      UINT64_C(0x3ff0000000000001), UINT64_C(0x4000000000000000),
      UINT64_C(0x7fefffffffffffff), UINT64_C(0xffefffffffffffff),
      UINT64_C(0x7ff0000000000000), UINT64_C(0xfff0000000000000),
      UINT64_C(0x7ff8000000000000), UINT64_C(0x7ff0000000000001),
  };

  for (unsigned int left = 0;
       left != sizeof(single_edges) / sizeof(single_edges[0]); ++left)
    for (unsigned int right = 0;
         right != sizeof(single_edges) / sizeof(single_edges[0]); ++right)
      if (check_single_pair(single_edges[left], single_edges[right]))
        return 1;

  for (unsigned int left = 0;
       left != sizeof(double_edges) / sizeof(double_edges[0]); ++left)
    for (unsigned int right = 0;
         right != sizeof(double_edges) / sizeof(double_edges[0]); ++right)
      if (check_double_pair(double_edges[left], double_edges[right]))
        return 1;

  for (unsigned int iteration = 0; iteration != 500000u; ++iteration)
    if (check_single_pair((uint32_t)next_random(),
                          (uint32_t)next_random()))
      return 1;

  for (unsigned int iteration = 0; iteration != 500000u; ++iteration)
    if (check_double_pair(next_random(), next_random()))
      return 1;

  return 0;
}
