/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */

#include <unistd.h>

typedef unsigned _BitInt(128) u128;
typedef _BitInt(128) s128;
typedef unsigned _BitInt(65) u65;
typedef _BitInt(65) s65;
typedef unsigned _BitInt(80) u80;
typedef _BitInt(80) s80;
typedef unsigned _BitInt(127) u127;
typedef _BitInt(127) s127;

#define DEFINE_WIDTH_CONVERSIONS(tag, signed_type, unsigned_type)              \
  __attribute__((noinline)) static float tag##_s_to_float(signed_type value) { \
    return (float)value;                                                       \
  }                                                                            \
  __attribute__((noinline)) static float tag##_u_to_float(                     \
      unsigned_type value) {                                                   \
    return (float)value;                                                       \
  }                                                                            \
  __attribute__((noinline)) static double tag##_s_to_double(                   \
      signed_type value) {                                                     \
    return (double)value;                                                      \
  }                                                                            \
  __attribute__((noinline)) static double tag##_u_to_double(                   \
      unsigned_type value) {                                                   \
    return (double)value;                                                      \
  }                                                                            \
  __attribute__((noinline)) static long double tag##_s_to_long_double(         \
      signed_type value) {                                                     \
    return (long double)value;                                                 \
  }                                                                            \
  __attribute__((noinline)) static long double tag##_u_to_long_double(         \
      unsigned_type value) {                                                   \
    return (long double)value;                                                 \
  }                                                                            \
  __attribute__((noinline)) static signed_type tag##_float_to_s(float value) { \
    return (signed_type)value;                                                 \
  }                                                                            \
  __attribute__((noinline)) static unsigned_type tag##_float_to_u(             \
      float value) {                                                           \
    return (unsigned_type)value;                                               \
  }                                                                            \
  __attribute__((noinline)) static signed_type tag##_double_to_s(              \
      double value) {                                                          \
    return (signed_type)value;                                                 \
  }                                                                            \
  __attribute__((noinline)) static unsigned_type tag##_double_to_u(            \
      double value) {                                                          \
    return (unsigned_type)value;                                               \
  }                                                                            \
  __attribute__((noinline)) static signed_type tag##_long_double_to_s(         \
      long double value) {                                                     \
    return (signed_type)value;                                                 \
  }                                                                            \
  __attribute__((noinline)) static unsigned_type tag##_long_double_to_u(       \
      long double value) {                                                     \
    return (unsigned_type)value;                                               \
  }

DEFINE_WIDTH_CONVERSIONS(w65, s65, u65)
DEFINE_WIDTH_CONVERSIONS(w80, s80, u80)
DEFINE_WIDTH_CONVERSIONS(w127, s127, u127)

#define DEFINE_WIDTH_TEST(tag, signed_type, unsigned_type, shift, float_power, \
                          double_power, long_double_power)                     \
  static int test_##tag(void) {                                                \
    volatile unsigned_type unsigned_high = (unsigned_type)1 << (shift);        \
    volatile signed_type signed_min = -((signed_type)1 << ((shift) - 1)) -     \
                                      ((signed_type)1 << ((shift) - 1));       \
    volatile signed_type signed_positive = (signed_type)1 << ((shift) - 1);    \
    volatile float float_high = (float_power);                                 \
    volatile double double_high = (double_power);                              \
    volatile long double long_double_high = (long_double_power);               \
    if (tag##_u_to_float(unsigned_high) != (float_power) ||                    \
        tag##_s_to_float(signed_min) != -(float_power) ||                      \
        tag##_s_to_float(signed_positive) != (float_power) / 2.0f ||           \
        tag##_u_to_double(unsigned_high) != (double_power) ||                  \
        tag##_s_to_double(signed_min) != -(double_power) ||                    \
        tag##_s_to_double(signed_positive) != (double_power) / 2.0 ||          \
        tag##_u_to_long_double(unsigned_high) != (long_double_power) ||        \
        tag##_s_to_long_double(signed_min) != -(long_double_power) ||          \
        tag##_s_to_long_double(signed_positive) != (long_double_power) / 2.0L) \
      return 1;                                                                \
    if (tag##_float_to_u(float_high) != unsigned_high ||                       \
        tag##_float_to_s(-float_high) != signed_min ||                         \
        tag##_float_to_s(float_high / 2.0f) != signed_positive ||              \
        tag##_double_to_u(double_high) != unsigned_high ||                     \
        tag##_double_to_s(-double_high) != signed_min ||                       \
        tag##_double_to_s(double_high / 2.0) != signed_positive ||             \
        tag##_long_double_to_u(long_double_high) != unsigned_high ||           \
        tag##_long_double_to_s(-long_double_high) != signed_min ||             \
        tag##_long_double_to_s(long_double_high / 2.0L) != signed_positive)    \
      return 2;                                                                \
    return 0;                                                                  \
  }

DEFINE_WIDTH_TEST(w65, s65, u65, 64, 0x1p64f, 0x1p64, 0x1p64L)
DEFINE_WIDTH_TEST(w80, s80, u80, 79, 0x1p79f, 0x1p79, 0x1p79L)
DEFINE_WIDTH_TEST(w127, s127, u127, 126, 0x1p126f, 0x1p126, 0x1p126L)

__attribute__((noinline)) static float u128_to_float(u128 value) {
  return (float)value;
}

__attribute__((noinline)) static float s128_to_float(s128 value) {
  return (float)value;
}

__attribute__((noinline)) static double u128_to_double(u128 value) {
  return (double)value;
}

__attribute__((noinline)) static double s128_to_double(s128 value) {
  return (double)value;
}

__attribute__((noinline)) static u128 float_to_u128(float value) {
  return (u128)value;
}

__attribute__((noinline)) static s128 float_to_s128(float value) {
  return (s128)value;
}

__attribute__((noinline)) static u128 double_to_u128(double value) {
  return (u128)value;
}

__attribute__((noinline)) static s128 double_to_s128(double value) {
  return (s128)value;
}

__attribute__((noinline)) static long double u128_to_long_double(u128 value) {
  return (long double)value;
}

__attribute__((noinline)) static long double s128_to_long_double(s128 value) {
  return (long double)value;
}

__attribute__((noinline)) static u128 long_double_to_u128(long double value) {
  return (u128)value;
}

__attribute__((noinline)) static s128 long_double_to_s128(long double value) {
  return (s128)value;
}

static int run_tests(void) {
  const u128 two64 = (u128)1 << 64;
  const u128 two127 = (u128)1 << 127;
  const u128 unsigned_max = ~(u128)0;
  const s128 signed_min = -((s128)1 << 126) - ((s128)1 << 126);
  volatile u128 one_above_64 = two64 + 1;
  volatile s128 signed_one_above_64 = (s128)one_above_64;
  volatile u128 float_halfway = two64 + ((u128)1 << 40);
  volatile u128 float_above_halfway = float_halfway + 1;
  volatile u128 double_halfway = two64 + ((u128)1 << 11);
  volatile u128 double_above_halfway = double_halfway + 1;

  if (test_w65() != 0)
    return 13;
  if (test_w80() != 0)
    return 14;
  if (test_w127() != 0)
    return 15;

  /* Integer-to-FP conversions round to nearest, ties to even. */
  if (u128_to_float(float_halfway) != 0x1p64f ||
      u128_to_float(float_above_halfway) != 0x1.000002p64f)
    return 1;
  if (u128_to_double(double_halfway) != 0x1p64 ||
      u128_to_double(double_above_halfway) != 0x1.0000000000001p64)
    return 2;
  if (s128_to_float(-(s128)float_halfway) != -0x1p64f ||
      s128_to_float(-(s128)float_above_halfway) != -0x1.000002p64f)
    return 3;
  if (s128_to_double(-(s128)double_halfway) != -0x1p64 ||
      s128_to_double(-(s128)double_above_halfway) != -0x1.0000000000001p64)
    return 4;
  if (u128_to_float(one_above_64) != 0x1p64f ||
      u128_to_double(one_above_64) != 0x1p64 ||
      s128_to_float(signed_one_above_64) != 0x1p64f ||
      s128_to_float(-signed_one_above_64) != -0x1p64f ||
      s128_to_double(signed_one_above_64) != 0x1p64 ||
      s128_to_double(-signed_one_above_64) != -0x1p64)
    return 5;
  if (s128_to_float(signed_min) != -0x1p127f ||
      s128_to_double(signed_min) != -0x1p127 ||
      u128_to_double(two127) != 0x1p127 ||
      u128_to_long_double(two127) != 0x1p127L ||
      u128_to_double(unsigned_max) != 0x1p128 ||
      u128_to_long_double(unsigned_max) != 0x1p128L)
    return 6;

  /* Long double is binary64 on IA16 and must use the DF helpers. */
  if (u128_to_long_double(double_halfway) != 0x1p64L ||
      u128_to_long_double(double_above_halfway) != 0x1.0000000000001p64L)
    return 7;
  if (s128_to_long_double(-(s128)double_halfway) != -0x1p64L ||
      s128_to_long_double(-(s128)double_above_halfway) !=
          -0x1.0000000000001p64L)
    return 8;

  /* FP-to-integer conversions truncate toward zero, including TI results. */
  if (float_to_s128(1.75f) != 1 || float_to_s128(-1.75f) != -1 ||
      double_to_s128(1.75) != 1 || double_to_s128(-1.75) != -1)
    return 9;
  if (float_to_u128(1.75f) != 1 || double_to_u128(1.75) != 1 ||
      long_double_to_u128(1.75L) != 1 || long_double_to_u128(-0.0L) != 0)
    return 10;

  if (float_to_u128(0x1p100f) != ((u128)1 << 100) ||
      double_to_u128(0x1p100) != ((u128)1 << 100) ||
      long_double_to_u128(0x1p127L) != two127)
    return 11;
  if (float_to_s128(-0x1p100f) != -((s128)1 << 100) ||
      double_to_s128(-0x1p100) != -((s128)1 << 100) ||
      long_double_to_s128(-0x1p127L) != signed_min)
    return 12;

  return 0;
}

static int passed;

int main(void) {
  int result = run_tests();
  passed = result == 0;
  return result;
}

__attribute__((destructor)) static void receipt(void) {
  static const char pass[] = "PASS BITINT FP 226\n";
  static const char fail[] = "FAIL BITINT FP 226\n";
  const char *message = passed ? pass : fail;
  write(1, message, passed ? sizeof(pass) - 1 : sizeof(fail) - 1);
}
