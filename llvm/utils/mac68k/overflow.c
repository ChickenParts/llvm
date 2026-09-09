//===-- overflow.c - Checked integer helpers for classic Mac 68K -*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Compiler-generated checked arithmetic calls use these entry points. All
// potentially overflowing operations are performed in unsigned arithmetic or
// through the split-word 64-bit runtime, avoiding undefined behavior in the
// implementation itself.
//
//===----------------------------------------------------------------------===//

#if defined(__clang__)
#pragma clang optimize off
#endif

#ifndef MAC68K_BUILTINS_ABORT
void abort(void);
#define MAC68K_BUILTINS_ABORT() abort()
#endif

typedef __INT32_TYPE__ mac68k_overflow_s32;
typedef __UINT32_TYPE__ mac68k_overflow_u32;
typedef long long mac68k_overflow_s64;
typedef unsigned long long mac68k_overflow_u64;

#define MAC68K_S32_SIGN ((mac68k_overflow_u32)0x80000000u)
#define MAC68K_S32_MAX ((mac68k_overflow_s32)0x7fffffffu)
#define MAC68K_S32_MIN ((mac68k_overflow_s32)MAC68K_S32_SIGN)
#define MAC68K_S64_SIGN ((mac68k_overflow_u64)1u << 63)
#define MAC68K_S64_MIN ((mac68k_overflow_s64)MAC68K_S64_SIGN)

mac68k_overflow_s64 __muldi3(mac68k_overflow_s64 left,
                             mac68k_overflow_s64 right);
mac68k_overflow_s64 __divdi3(mac68k_overflow_s64 numerator,
                             mac68k_overflow_s64 denominator);

static __attribute__((__noreturn__)) void mac68k_overflow_trap(void) {
  MAC68K_BUILTINS_ABORT();
  __builtin_unreachable();
}

mac68k_overflow_s32 __mulosi4(mac68k_overflow_s32 left,
                              mac68k_overflow_s32 right, int *overflow) {
  mac68k_overflow_s64 product =
      (mac68k_overflow_s64)left * (mac68k_overflow_s64)right;
  mac68k_overflow_u32 low = (mac68k_overflow_u32)product;

  if (overflow != 0)
    *overflow = product > (mac68k_overflow_s64)MAC68K_S32_MAX ||
                product < (mac68k_overflow_s64)MAC68K_S32_MIN;
  return (mac68k_overflow_s32)low;
}

mac68k_overflow_s64 __mulodi4(mac68k_overflow_s64 left,
                              mac68k_overflow_s64 right, int *overflow) {
  mac68k_overflow_s64 product;
  int failed = 0;

  if (left == 0 || right == 0) {
    product = 0;
  } else if ((left == MAC68K_S64_MIN && right == -1) ||
             (right == MAC68K_S64_MIN && left == -1)) {
    product = MAC68K_S64_MIN;
    failed = 1;
  } else {
    product = __muldi3(left, right);
    failed = __divdi3(product, right) != left;
  }

  if (overflow != 0)
    *overflow = failed;
  return product;
}

mac68k_overflow_s32 __addvsi3(mac68k_overflow_s32 left,
                              mac68k_overflow_s32 right) {
  mac68k_overflow_u32 unsigned_left = (mac68k_overflow_u32)left;
  mac68k_overflow_u32 unsigned_right = (mac68k_overflow_u32)right;
  mac68k_overflow_u32 result = unsigned_left + unsigned_right;

  if (((unsigned_left ^ result) & (unsigned_right ^ result) &
       MAC68K_S32_SIGN) != 0u)
    mac68k_overflow_trap();
  return (mac68k_overflow_s32)result;
}

mac68k_overflow_s32 __subvsi3(mac68k_overflow_s32 left,
                              mac68k_overflow_s32 right) {
  mac68k_overflow_u32 unsigned_left = (mac68k_overflow_u32)left;
  mac68k_overflow_u32 unsigned_right = (mac68k_overflow_u32)right;
  mac68k_overflow_u32 result = unsigned_left - unsigned_right;

  if (((unsigned_left ^ unsigned_right) & (unsigned_left ^ result) &
       MAC68K_S32_SIGN) != 0u)
    mac68k_overflow_trap();
  return (mac68k_overflow_s32)result;
}

mac68k_overflow_s32 __mulvsi3(mac68k_overflow_s32 left,
                              mac68k_overflow_s32 right) {
  int overflow;
  mac68k_overflow_s32 result = __mulosi4(left, right, &overflow);

  if (overflow)
    mac68k_overflow_trap();
  return result;
}

mac68k_overflow_s32 __negvsi2(mac68k_overflow_s32 value) {
  if (value == MAC68K_S32_MIN)
    mac68k_overflow_trap();
  return (mac68k_overflow_s32)(0u - (mac68k_overflow_u32)value);
}

mac68k_overflow_s32 __absvsi2(mac68k_overflow_s32 value) {
  return value < 0 ? __negvsi2(value) : value;
}

mac68k_overflow_s64 __addvdi3(mac68k_overflow_s64 left,
                              mac68k_overflow_s64 right) {
  mac68k_overflow_u64 unsigned_left = (mac68k_overflow_u64)left;
  mac68k_overflow_u64 unsigned_right = (mac68k_overflow_u64)right;
  mac68k_overflow_u64 result = unsigned_left + unsigned_right;

  if (((unsigned_left ^ result) & (unsigned_right ^ result) &
       MAC68K_S64_SIGN) != 0u)
    mac68k_overflow_trap();
  return (mac68k_overflow_s64)result;
}

mac68k_overflow_s64 __subvdi3(mac68k_overflow_s64 left,
                              mac68k_overflow_s64 right) {
  mac68k_overflow_u64 unsigned_left = (mac68k_overflow_u64)left;
  mac68k_overflow_u64 unsigned_right = (mac68k_overflow_u64)right;
  mac68k_overflow_u64 result = unsigned_left - unsigned_right;

  if (((unsigned_left ^ unsigned_right) & (unsigned_left ^ result) &
       MAC68K_S64_SIGN) != 0u)
    mac68k_overflow_trap();
  return (mac68k_overflow_s64)result;
}

mac68k_overflow_s64 __mulvdi3(mac68k_overflow_s64 left,
                              mac68k_overflow_s64 right) {
  int overflow;
  mac68k_overflow_s64 result = __mulodi4(left, right, &overflow);

  if (overflow)
    mac68k_overflow_trap();
  return result;
}

mac68k_overflow_s64 __negvdi2(mac68k_overflow_s64 value) {
  if (value == MAC68K_S64_MIN)
    mac68k_overflow_trap();
  return (mac68k_overflow_s64)(0u - (mac68k_overflow_u64)value);
}

mac68k_overflow_s64 __absvdi2(mac68k_overflow_s64 value) {
  return value < 0 ? __negvdi2(value) : value;
}

#undef MAC68K_S32_SIGN
#undef MAC68K_S32_MAX
#undef MAC68K_S32_MIN
#undef MAC68K_S64_SIGN
#undef MAC68K_S64_MIN

#if defined(__clang__)
#pragma clang optimize on
#endif
