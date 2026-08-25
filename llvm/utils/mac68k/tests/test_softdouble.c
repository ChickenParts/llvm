// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern double __adddf3(double, double);
extern double __subdf3(double, double);
extern double __muldf3(double, double);
extern double __divdf3(double, double);
extern double __negdf2(double);

static uint64_t random_state = UINT64_C(0x127f39a6b4c8d5e1);

static uint64_t next_random(void) {
  random_state ^= random_state << 7;
  random_state ^= random_state >> 9;
  random_state ^= random_state << 8;
  return random_state;
}

static double double_from_bits(uint64_t bits) {
  double value;
  memcpy(&value, &bits, sizeof(value));
  return value;
}

static uint64_t double_bits(double value) {
  uint64_t bits;
  memcpy(&bits, &value, sizeof(bits));
  return bits;
}

static int double_is_nan(uint64_t bits) {
  return (bits & UINT64_C(0x7fffffffffffffff)) >
         UINT64_C(0x7ff0000000000000);
}

static int check_result(const char *operation, uint64_t left, uint64_t right,
                        uint64_t actual, uint64_t expected) {
  if ((double_is_nan(expected) && double_is_nan(actual)) ||
      actual == expected)
    return 0;

  fprintf(stderr,
          "%s mismatch: %016llx, %016llx -> %016llx; expected %016llx\n",
          operation, (unsigned long long)left, (unsigned long long)right,
          (unsigned long long)actual, (unsigned long long)expected);
  return 1;
}

static int check_pair(uint64_t left_bits, uint64_t right_bits) {
  double left = double_from_bits(left_bits);
  double right = double_from_bits(right_bits);
  volatile double volatile_left = left;
  volatile double volatile_right = right;

  if (check_result("__adddf3", left_bits, right_bits,
                   double_bits(__adddf3(left, right)),
                   double_bits(volatile_left + volatile_right)) ||
      check_result("__subdf3", left_bits, right_bits,
                   double_bits(__subdf3(left, right)),
                   double_bits(volatile_left - volatile_right)) ||
      check_result("__muldf3", left_bits, right_bits,
                   double_bits(__muldf3(left, right)),
                   double_bits(volatile_left * volatile_right)) ||
      check_result("__divdf3", left_bits, right_bits,
                   double_bits(__divdf3(left, right)),
                   double_bits(volatile_left / volatile_right)))
    return 1;
  return 0;
}

int main(void) {
  static const uint64_t edges[] = {
      UINT64_C(0x0000000000000000), UINT64_C(0x8000000000000000),
      UINT64_C(0x0000000000000001), UINT64_C(0x0000000000000002),
      UINT64_C(0x000fffffffffffff), UINT64_C(0x0010000000000000),
      UINT64_C(0x0010000000000001), UINT64_C(0x3ca0000000000000),
      UINT64_C(0x3fdfffffffffffff), UINT64_C(0x3fe0000000000000),
      UINT64_C(0x3fe0000000000001), UINT64_C(0x3ff0000000000000),
      UINT64_C(0x3ff0000000000001), UINT64_C(0x4000000000000000),
      UINT64_C(0x7fefffffffffffff), UINT64_C(0xffefffffffffffff),
      UINT64_C(0x7ff0000000000000), UINT64_C(0xfff0000000000000),
      UINT64_C(0x7ff8000000000000), UINT64_C(0x7ff0000000000001),
      UINT64_C(0xfff0000000000001),
  };

  for (unsigned int left = 0; left != sizeof(edges) / sizeof(edges[0]);
       ++left)
    for (unsigned int right = 0; right != sizeof(edges) / sizeof(edges[0]);
         ++right)
      if (check_pair(edges[left], edges[right]))
        return 1;

  for (unsigned int iteration = 0; iteration != 2000000u; ++iteration)
    if (check_pair(next_random(), next_random()))
      return 1;

  for (unsigned int iteration = 0; iteration != 1000000u; ++iteration) {
    uint64_t input = next_random();
    uint64_t expected = input ^ UINT64_C(0x8000000000000000);
    uint64_t actual = double_bits(__negdf2(double_from_bits(input)));
    if (actual != expected) {
      fprintf(stderr, "__negdf2 mismatch: %016llx -> %016llx\n",
              (unsigned long long)input, (unsigned long long)actual);
      return 1;
    }
  }

  return 0;
}
