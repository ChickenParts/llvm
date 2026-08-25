//===-- test_softfloat.c - Test classic Mac binary32 runtime ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
#include <stdio.h>

float __addsf3(float, float);
float __subsf3(float, float);
float __mulsf3(float, float);
float __divsf3(float, float);
float __negsf2(float);
int __cmpsf2(float, float);
int __eqsf2(float, float);
int __gesf2(float, float);
int __gtsf2(float, float);
int __lesf2(float, float);
int __ltsf2(float, float);
int __nesf2(float, float);
int __unordsf2(float, float);

union float_bits {
  float value;
  uint32_t bits;
};

typedef float (*binary_operation)(float, float);

static uint32_t to_bits(float value) {
  union float_bits bits;
  bits.value = value;
  return bits.bits;
}

static float from_bits(uint32_t bits) {
  union float_bits value;
  value.bits = bits;
  return value.value;
}

static int is_nan_bits(uint32_t bits) {
  return (bits & UINT32_C(0x7fffffff)) > UINT32_C(0x7f800000);
}

__attribute__((noinline)) static float hardware_add(float left, float right) {
  volatile float a = left;
  volatile float b = right;
  return a + b;
}

__attribute__((noinline)) static float hardware_subtract(float left,
                                                          float right) {
  volatile float a = left;
  volatile float b = right;
  return a - b;
}

__attribute__((noinline)) static float hardware_multiply(float left,
                                                          float right) {
  volatile float a = left;
  volatile float b = right;
  return a * b;
}

__attribute__((noinline)) static float hardware_divide(float left,
                                                        float right) {
  volatile float a = left;
  volatile float b = right;
  return a / b;
}

static int equivalent_result(uint32_t actual, uint32_t expected) {
  if (is_nan_bits(expected))
    return is_nan_bits(actual);
  return actual == expected;
}

static int check_operation(const char *name, binary_operation software,
                           binary_operation hardware, uint32_t left_bits,
                           uint32_t right_bits) {
  float left = from_bits(left_bits);
  float right = from_bits(right_bits);
  uint32_t actual = to_bits(software(left, right));
  uint32_t expected = to_bits(hardware(left, right));

  if (equivalent_result(actual, expected))
    return 0;
  fprintf(stderr,
          "%s mismatch: %08x and %08x produced %08x, expected %08x\n", name,
          (unsigned int)left_bits, (unsigned int)right_bits,
          (unsigned int)actual, (unsigned int)expected);
  return 1;
}

static int numeric_compare(float left, float right) {
  if (left < right)
    return -1;
  if (left > right)
    return 1;
  return 0;
}

static int check_comparisons(uint32_t left_bits, uint32_t right_bits) {
  float left = from_bits(left_bits);
  float right = from_bits(right_bits);
  int unordered = is_nan_bits(left_bits) || is_nan_bits(right_bits);
  int ordered = unordered ? 0 : numeric_compare(left, right);
  int failure = 0;

#define CHECK_COMPARE(expression, expected)                                  \
  do {                                                                       \
    int actual_value = (expression);                                         \
    int expected_value = (expected);                                         \
    if (actual_value != expected_value) {                                    \
      fprintf(stderr,                                                        \
              #expression " mismatch: %08x and %08x produced %d, expected " \
                          "%d\n",                                           \
              (unsigned int)left_bits, (unsigned int)right_bits,             \
              actual_value, expected_value);                                 \
      failure = 1;                                                           \
    }                                                                        \
  } while (0)

  CHECK_COMPARE(__lesf2(left, right), unordered ? 1 : ordered);
  CHECK_COMPARE(__cmpsf2(left, right), unordered ? 1 : ordered);
  CHECK_COMPARE(__eqsf2(left, right), unordered ? 1 : ordered);
  CHECK_COMPARE(__ltsf2(left, right), unordered ? 1 : ordered);
  CHECK_COMPARE(__nesf2(left, right), unordered ? 1 : ordered);
  CHECK_COMPARE(__gesf2(left, right), unordered ? -1 : ordered);
  CHECK_COMPARE(__gtsf2(left, right), unordered ? -1 : ordered);
  CHECK_COMPARE(__unordsf2(left, right), unordered);
#undef CHECK_COMPARE
  return failure;
}

static uint32_t random_state = UINT32_C(0x6d2b79f5);

static uint32_t next_random(void) {
  random_state = random_state * UINT32_C(1664525) + UINT32_C(1013904223);
  return random_state;
}

int main(void) {
  static const uint32_t edge_cases[] = {
      UINT32_C(0x00000000), UINT32_C(0x80000000),
      UINT32_C(0x00000001), UINT32_C(0x80000001),
      UINT32_C(0x00000002), UINT32_C(0x80000002),
      UINT32_C(0x007fffff), UINT32_C(0x807fffff),
      UINT32_C(0x00800000), UINT32_C(0x80800000),
      UINT32_C(0x3f000000), UINT32_C(0xbf000000),
      UINT32_C(0x3f800000), UINT32_C(0xbf800000),
      UINT32_C(0x40000000), UINT32_C(0xc0000000),
      UINT32_C(0x40400000), UINT32_C(0xc0400000),
      UINT32_C(0x7f7fffff), UINT32_C(0xff7fffff),
      UINT32_C(0x7f800000), UINT32_C(0xff800000),
      UINT32_C(0x7fc00000), UINT32_C(0xffc00000),
      UINT32_C(0x7f800001), UINT32_C(0xff800001),
  };
  unsigned int left;
  unsigned int right;
  unsigned int iteration;

  for (left = 0; left != sizeof(edge_cases) / sizeof(edge_cases[0]); ++left) {
    if (to_bits(__negsf2(from_bits(edge_cases[left]))) !=
        (edge_cases[left] ^ UINT32_C(0x80000000))) {
      fprintf(stderr, "negsf2 mismatch for %08x\n",
              (unsigned int)edge_cases[left]);
      return 1;
    }
    for (right = 0; right != sizeof(edge_cases) / sizeof(edge_cases[0]);
         ++right) {
      if (check_operation("add", __addsf3, hardware_add, edge_cases[left],
                          edge_cases[right]) ||
          check_operation("subtract", __subsf3, hardware_subtract,
                          edge_cases[left], edge_cases[right]) ||
          check_operation("multiply", __mulsf3, hardware_multiply,
                          edge_cases[left], edge_cases[right]) ||
          check_operation("divide", __divsf3, hardware_divide,
                          edge_cases[left], edge_cases[right]) ||
          check_comparisons(edge_cases[left], edge_cases[right]))
        return 1;
    }
  }

  for (iteration = 0; iteration != 250000u; ++iteration) {
    uint32_t left_value = next_random();
    uint32_t right_value = next_random();
    if (check_operation("add", __addsf3, hardware_add, left_value,
                        right_value) ||
        check_operation("subtract", __subsf3, hardware_subtract, left_value,
                        right_value) ||
        check_operation("multiply", __mulsf3, hardware_multiply, left_value,
                        right_value) ||
        check_operation("divide", __divsf3, hardware_divide, left_value,
                        right_value) ||
        check_comparisons(left_value, right_value))
      return 1;
  }

  return 0;
}
