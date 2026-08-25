//===-- fpcompare.c - IEEE comparisons for classic Mac 68K -----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Integer-only binary32 and binary64 comparison entry points. The return and
// unordered conventions match compiler-rt/libgcc: the "le" family reports an
// unordered comparison as +1, while the "ge" family reports it as -1.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_compare_u32;
typedef unsigned long long mac68k_compare_u64;

union mac68k_compare_single {
  float value;
  mac68k_compare_u32 bits;
};

union mac68k_compare_double {
  double value;
  mac68k_compare_u64 bits;
};

static mac68k_compare_u32 mac68k_compare_single_bits(float value) {
  union mac68k_compare_single bits;
  bits.value = value;
  return bits.bits;
}

static mac68k_compare_u64 mac68k_compare_double_bits(double value) {
  union mac68k_compare_double bits;
  bits.value = value;
  return bits.bits;
}

static int mac68k_compare_binary32(mac68k_compare_u32 left,
                                   mac68k_compare_u32 right,
                                   int unordered_result) {
  mac68k_compare_u32 left_absolute = left & 0x7fffffffu;
  mac68k_compare_u32 right_absolute = right & 0x7fffffffu;
  int left_nan = left_absolute > 0x7f800000u;
  int right_nan = right_absolute > 0x7f800000u;

  if (left_nan || right_nan)
    return unordered_result;
  if ((left_absolute | right_absolute) == 0u)
    return 0;
  if ((left ^ right) & 0x80000000u)
    return (left & 0x80000000u) != 0u ? -1 : 1;
  if (left == right)
    return 0;
  if ((left & 0x80000000u) == 0u)
    return left < right ? -1 : 1;
  return left > right ? -1 : 1;
}

static int mac68k_compare_binary64(mac68k_compare_u64 left,
                                   mac68k_compare_u64 right,
                                   int unordered_result) {
  const mac68k_compare_u64 sign = (mac68k_compare_u64)1u << 63;
  const mac68k_compare_u64 infinity =
      (mac68k_compare_u64)0x7ffu << 52;
  mac68k_compare_u64 left_absolute = left & ~sign;
  mac68k_compare_u64 right_absolute = right & ~sign;
  int left_nan = left_absolute > infinity;
  int right_nan = right_absolute > infinity;

  if (left_nan || right_nan)
    return unordered_result;
  if ((left_absolute | right_absolute) == 0u)
    return 0;
  if ((left ^ right) & sign)
    return (left & sign) != 0u ? -1 : 1;
  if (left == right)
    return 0;
  if ((left & sign) == 0u)
    return left < right ? -1 : 1;
  return left > right ? -1 : 1;
}

int __lesf2(float left, float right) {
  return mac68k_compare_binary32(mac68k_compare_single_bits(left),
                                 mac68k_compare_single_bits(right), 1);
}

int __gesf2(float left, float right) {
  return mac68k_compare_binary32(mac68k_compare_single_bits(left),
                                 mac68k_compare_single_bits(right), -1);
}

int __eqsf2(float left, float right) { return __lesf2(left, right); }
int __nesf2(float left, float right) { return __lesf2(left, right); }
int __ltsf2(float left, float right) { return __lesf2(left, right); }
int __gtsf2(float left, float right) { return __gesf2(left, right); }
int __cmpsf2(float left, float right) { return __lesf2(left, right); }

int __unordsf2(float left, float right) {
  mac68k_compare_u32 left_absolute =
      mac68k_compare_single_bits(left) & 0x7fffffffu;
  mac68k_compare_u32 right_absolute =
      mac68k_compare_single_bits(right) & 0x7fffffffu;
  return left_absolute > 0x7f800000u || right_absolute > 0x7f800000u;
}

int __ledf2(double left, double right) {
  return mac68k_compare_binary64(mac68k_compare_double_bits(left),
                                 mac68k_compare_double_bits(right), 1);
}

int __gedf2(double left, double right) {
  return mac68k_compare_binary64(mac68k_compare_double_bits(left),
                                 mac68k_compare_double_bits(right), -1);
}

int __eqdf2(double left, double right) { return __ledf2(left, right); }
int __nedf2(double left, double right) { return __ledf2(left, right); }
int __ltdf2(double left, double right) { return __ledf2(left, right); }
int __gtdf2(double left, double right) { return __gedf2(left, right); }
int __cmpdf2(double left, double right) { return __ledf2(left, right); }

int __unorddf2(double left, double right) {
  const mac68k_compare_u64 sign = (mac68k_compare_u64)1u << 63;
  const mac68k_compare_u64 infinity =
      (mac68k_compare_u64)0x7ffu << 52;
  mac68k_compare_u64 left_absolute =
      mac68k_compare_double_bits(left) & ~sign;
  mac68k_compare_u64 right_absolute =
      mac68k_compare_double_bits(right) & ~sign;
  return left_absolute > infinity || right_absolute > infinity;
}

#if defined(__clang__)
#pragma clang optimize on
#endif
