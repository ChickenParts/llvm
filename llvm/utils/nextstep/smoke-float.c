//===-- smoke-float.c - NeXTSTEP floating-point runtime smoke test --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

#define NOINLINE __attribute__((noinline))
#define BINARY_OP(name, type, op)                                              \
  NOINLINE type name(type a, type b) {                                         \
    volatile type x = a;                                                       \
    volatile type y = b;                                                       \
    return x op y;                                                             \
  }
#define COMPARE_OP(name, type, op)                                             \
  NOINLINE int name(type a, type b) {                                          \
    volatile type x = a;                                                       \
    volatile type y = b;                                                       \
    return x op y;                                                             \
  }

BINARY_OP(add_f, float, +)
BINARY_OP(sub_f, float, -)
BINARY_OP(mul_f, float, *)
BINARY_OP(div_f, float, /)
BINARY_OP(add_d, double, +)
BINARY_OP(sub_d, double, -)
BINARY_OP(mul_d, double, *)
BINARY_OP(div_d, double, /)

COMPARE_OP(eq_f, float, ==)
COMPARE_OP(ne_f, float, !=)
COMPARE_OP(lt_f, float, <)
COMPARE_OP(le_f, float, <=)
COMPARE_OP(gt_f, float, >)
COMPARE_OP(ge_f, float, >=)
COMPARE_OP(eq_d, double, ==)
COMPARE_OP(ne_d, double, !=)
COMPARE_OP(lt_d, double, <)
COMPARE_OP(le_d, double, <=)
COMPARE_OP(gt_d, double, >)
COMPARE_OP(ge_d, double, >=)

NOINLINE unsigned int compare_mask_f(float a, float b) {
  unsigned int mask = 0;
  if (eq_f(a, b))
    mask |= 1U;
  if (ne_f(a, b))
    mask |= 2U;
  if (lt_f(a, b))
    mask |= 4U;
  if (le_f(a, b))
    mask |= 8U;
  if (gt_f(a, b))
    mask |= 16U;
  if (ge_f(a, b))
    mask |= 32U;
  return mask;
}

NOINLINE unsigned int compare_mask_d(double a, double b) {
  unsigned int mask = 0;
  if (eq_d(a, b))
    mask |= 1U;
  if (ne_d(a, b))
    mask |= 2U;
  if (lt_d(a, b))
    mask |= 4U;
  if (le_d(a, b))
    mask |= 8U;
  if (gt_d(a, b))
    mask |= 16U;
  if (ge_d(a, b))
    mask |= 32U;
  return mask;
}

NOINLINE float int_to_f(int a) {
  volatile int x = a;
  return (float)x;
}
NOINLINE float uint_to_f(unsigned int a) {
  volatile unsigned int x = a;
  return (float)x;
}
NOINLINE double int_to_d(int a) {
  volatile int x = a;
  return (double)x;
}
NOINLINE double uint_to_d(unsigned int a) {
  volatile unsigned int x = a;
  return (double)x;
}
NOINLINE int f_to_int(float a) {
  volatile float x = a;
  return (int)x;
}
NOINLINE unsigned int f_to_uint(float a) {
  volatile float x = a;
  return (unsigned int)x;
}
NOINLINE int d_to_int(double a) {
  volatile double x = a;
  return (int)x;
}
NOINLINE unsigned int d_to_uint(double a) {
  volatile double x = a;
  return (unsigned int)x;
}
NOINLINE double f_to_d(float a) {
  volatile float x = a;
  return (double)x;
}
NOINLINE float d_to_f(double a) {
  volatile double x = a;
  return (float)x;
}

NOINLINE double call_strtod(const char *text, char **end) {
  return strtod(text, end);
}
NOINLINE double call_atof(const char *text) { return atof(text); }
NOINLINE double call_ldexp(double value, int exponent) {
  volatile double x = value;
  volatile int n = exponent;
  return ldexp(x, n);
}
NOINLINE double call_frexp(double value, int *exponent) {
  volatile double x = value;
  return frexp(x, exponent);
}

typedef union {
  float value;
  unsigned long bits;
} FloatBits;

typedef union {
  double value;
  unsigned long words[2];
} DoubleBits;

static float float_from_bits(unsigned long bits) {
  FloatBits value;
  value.bits = bits;
  return value.value;
}

static double double_from_bits(unsigned long high, unsigned long low) {
  DoubleBits value;
  value.words[0] = high;
  value.words[1] = low;
  return value.value;
}

static int is_big_endian_32(void) {
  union {
    unsigned long word;
    unsigned char bytes[4];
  } value;
  value.word = 1UL;
  return value.bytes[0] == 0 && value.bytes[3] == 1;
}

static int check_int(int code, const char *label, int actual, int expected) {
  if (actual == expected)
    return 0;
  (void)printf(
      "LLVM-NEXTSTEP-FLOAT-FAIL code=%d test=%s expected=%d actual=%d\n", code,
      label, expected, actual);
  return code;
}

static int check_float(int code, const char *label, float actual,
                       unsigned long expected) {
  FloatBits bits;
  bits.value = actual;
  if (bits.bits == expected)
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=%d test=%s expected=0x%08lx "
               "actual=0x%08lx\n",
               code, label, expected, bits.bits);
  return code;
}

static int check_double(int code, const char *label, double actual,
                        unsigned long expected_high,
                        unsigned long expected_low) {
  DoubleBits bits;
  bits.value = actual;
  if (bits.words[0] == expected_high && bits.words[1] == expected_low)
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=%d test=%s expected=0x%08lx%08lx "
               "actual=0x%08lx%08lx\n",
               code, label, expected_high, expected_low, bits.words[0],
               bits.words[1]);
  return code;
}

static int check_nan_float(int code, const char *label, float actual) {
  FloatBits bits;
  bits.value = actual;
  if ((bits.bits & 0x7f800000UL) == 0x7f800000UL &&
      (bits.bits & 0x007fffffUL) != 0)
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=%d test=%s expected=NaN-mask "
               "actual=0x%08lx\n",
               code, label, bits.bits);
  return code;
}

static int check_nan_double(int code, const char *label, double actual) {
  DoubleBits bits;
  bits.value = actual;
  if ((bits.words[0] & 0x7ff00000UL) == 0x7ff00000UL &&
      ((bits.words[0] & 0x000fffffUL) != 0 || bits.words[1] != 0))
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=%d test=%s expected=NaN-mask "
               "actual=0x%08lx%08lx\n",
               code, label, bits.words[0], bits.words[1]);
  return code;
}

static int check_strtod(double actual, char *end) {
  DoubleBits bits;
  bits.value = actual;
  if (bits.words[0] == 0x3ff80000UL && bits.words[1] == 0 && end != 0 &&
      *end == '\0')
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=14 test=stdlib.strtod "
               "expected=0x3ff8000000000000/end actual=0x%08lx%08lx\n",
               bits.words[0], bits.words[1]);
  return 14;
}

static int check_frexp(double actual, int exponent) {
  DoubleBits bits;
  bits.value = actual;
  if (bits.words[0] == 0x3fe80000UL && bits.words[1] == 0 && exponent == 3)
    return 0;
  (void)printf("LLVM-NEXTSTEP-FLOAT-FAIL code=17 test=math.frexp "
               "expected=0x3fe8000000000000/3 actual=0x%08lx%08lx/%d\n",
               bits.words[0], bits.words[1], exponent);
  return 17;
}

#define RUN(check)                                                             \
  do {                                                                         \
    result = (check);                                                          \
    if (result != 0)                                                           \
      return result;                                                           \
  } while (0)

int main(int argc, char **argv) {
  int result;
  int exponent;
  int layout_ok;
  char *end;
  float f_zero, f_negative_zero, f_one, f_two, f_nan, f_subnormal;
  float f_one_half, f_two_quarter, f_five_half, f_two_half, f_seven_half;
  float f_conversion;
  double d_zero, d_negative_zero, d_one, d_two, d_nan, d_subnormal;
  double d_one_half, d_two_quarter, d_five_half, d_two_half, d_seven_half;
  double d_conversion;
  double runtime_value;

  (void)argv;
  if (argc != 1)
    return check_int(1, "argc", argc, 1);
  layout_ok = sizeof(float) == 4 && sizeof(double) == 8 && sizeof(int) == 4 &&
              sizeof(unsigned int) == 4 && sizeof(unsigned long) == 4 &&
              is_big_endian_32();
  RUN(check_int(1, "32-bit-big-endian-IEEE-layout", layout_ok, 1));

  f_zero = float_from_bits(0x00000000UL);
  f_negative_zero = float_from_bits(0x80000000UL);
  f_one = float_from_bits(0x3f800000UL);
  f_two = float_from_bits(0x40000000UL);
  f_nan = float_from_bits(0x7fc00000UL);
  f_subnormal = float_from_bits(0x00000001UL);
  f_one_half = float_from_bits(0x3fc00000UL);
  f_two_quarter = float_from_bits(0x40100000UL);
  f_five_half = float_from_bits(0x40b00000UL);
  f_two_half = float_from_bits(0x40200000UL);
  f_seven_half = float_from_bits(0x40f00000UL);

  d_zero = double_from_bits(0x00000000UL, 0x00000000UL);
  d_negative_zero = double_from_bits(0x80000000UL, 0x00000000UL);
  d_one = double_from_bits(0x3ff00000UL, 0x00000000UL);
  d_two = double_from_bits(0x40000000UL, 0x00000000UL);
  d_nan = double_from_bits(0x7ff80000UL, 0x00000000UL);
  d_subnormal = double_from_bits(0x00000000UL, 0x00000001UL);
  d_one_half = double_from_bits(0x3ff80000UL, 0x00000000UL);
  d_two_quarter = double_from_bits(0x40020000UL, 0x00000000UL);
  d_five_half = double_from_bits(0x40160000UL, 0x00000000UL);
  d_two_half = double_from_bits(0x40040000UL, 0x00000000UL);
  d_seven_half = double_from_bits(0x401e0000UL, 0x00000000UL);

  RUN(check_float(2, "add.f", add_f(f_one_half, f_two_quarter), 0x40700000UL));
  RUN(check_float(2, "sub.f", sub_f(f_five_half, f_two_quarter), 0x40500000UL));
  RUN(check_float(2, "mul.f", mul_f(f_one_half, f_two_half), 0x40700000UL));
  RUN(check_float(2, "div.f", div_f(f_seven_half, f_two_half), 0x40400000UL));
  RUN(check_double(3, "add.d", add_d(d_one_half, d_two_quarter), 0x400e0000UL,
                   0x00000000UL));
  RUN(check_double(3, "sub.d", sub_d(d_five_half, d_two_quarter), 0x400a0000UL,
                   0x00000000UL));
  RUN(check_double(3, "mul.d", mul_d(d_one_half, d_two_half), 0x400e0000UL,
                   0x00000000UL));
  RUN(check_double(3, "div.d", div_d(d_seven_half, d_two_half), 0x40080000UL,
                   0x00000000UL));

  RUN(check_int(4, "compare.f.ordered", compare_mask_f(f_one, f_two), 14));
  RUN(check_int(5, "compare.f.unordered", compare_mask_f(f_nan, f_one), 2));
  RUN(check_int(6, "compare.f.signed-zero",
                compare_mask_f(f_negative_zero, f_zero), 41));
  RUN(check_int(7, "compare.d.ordered", compare_mask_d(d_one, d_two), 14));
  RUN(check_int(8, "compare.d.unordered", compare_mask_d(d_nan, d_one), 2));
  RUN(check_int(9, "compare.d.signed-zero",
                compare_mask_d(d_negative_zero, d_zero), 41));

  RUN(check_float(10, "signed-zero.f", mul_f(f_negative_zero, f_one),
                  0x80000000UL));
  RUN(check_double(11, "signed-zero.d", mul_d(d_negative_zero, d_one),
                   0x80000000UL, 0x00000000UL));
  RUN(check_float(10, "infinity.f", div_f(f_one, f_zero), 0x7f800000UL));
  RUN(check_double(11, "infinity.d", div_d(d_one, d_zero), 0x7ff00000UL,
                   0x00000000UL));
  RUN(check_float(10, "subnormal.f", add_f(f_subnormal, f_subnormal),
                  0x00000002UL));
  RUN(check_double(11, "subnormal.d", add_d(d_subnormal, d_subnormal),
                   0x00000000UL, 0x00000002UL));
  RUN(check_nan_float(10, "NaN-class.f", add_f(f_nan, f_one)));
  RUN(check_nan_double(11, "NaN-class.d", add_d(d_nan, d_one)));

  /* The tie case checks the default round-to-nearest, ties-to-even result. */
  RUN(check_float(12, "int-to-float-tie", int_to_f(16777217), 0x4b800000UL));
  RUN(check_double(12, "int-to-double", int_to_d(-1234567), 0xc132d687UL,
                   0x00000000UL));
  RUN(check_float(12, "uint-to-float", uint_to_f(4294967295U), 0x4f800000UL));
  RUN(check_double(12, "uint-to-double", uint_to_d(4294967295U), 0x41efffffUL,
                   0xffe00000UL));
  f_conversion = float_from_bits(0x449a5800UL);                /* 1234.75 */
  d_conversion = double_from_bits(0xc0934b00UL, 0x00000000UL); /* -1234.75 */
  RUN(check_int(12, "float-to-int", f_to_int(f_conversion), 1234));
  RUN(check_int(12, "float-to-uint", (int)f_to_uint(f_conversion), 1234));
  RUN(check_int(12, "double-to-int", d_to_int(d_conversion), -1234));
  RUN(check_int(12, "double-to-uint",
                (int)d_to_uint(double_from_bits(0x40934b00UL, 0)), 1234));
  RUN(check_double(13, "float-to-double", f_to_d(f_subnormal), 0x36a00000UL,
                   0x00000000UL));
  RUN(check_float(13, "double-to-float", d_to_f(d_one_half), 0x3fc00000UL));

  end = (char *)0;
  runtime_value = call_strtod("1.5", &end);
  RUN(check_strtod(runtime_value, end));
  RUN(check_double(15, "stdlib.atof", call_atof("1.5"), 0x3ff80000UL,
                   0x00000000UL));
  RUN(check_double(16, "math.ldexp", call_ldexp(d_one_half, 2), 0x40180000UL,
                   0x00000000UL));
  exponent = 0;
  runtime_value = call_frexp(double_from_bits(0x40180000UL, 0), &exponent);
  RUN(check_frexp(runtime_value, exponent));

  if (printf("LLVM-NEXTSTEP-FLOAT-PASS argc=%d\n", argc) < 0)
    return 18;
  return 0;
}
