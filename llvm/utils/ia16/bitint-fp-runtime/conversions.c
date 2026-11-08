/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */

#include <unistd.h>

typedef unsigned _BitInt(128) u128;
typedef _BitInt(128) s128;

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
      s128_to_double(-(s128)double_above_halfway) !=
          -0x1.0000000000001p64)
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
      long_double_to_u128(1.75L) != 1 ||
      long_double_to_u128(-0.0L) != 0)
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
