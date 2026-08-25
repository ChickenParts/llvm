// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <assert.h>
#include <limits.h>
#include <setjmp.h>
#include <stdint.h>

static jmp_buf mac68k_test_trap;
static int mac68k_test_trap_count;

#define MAC68K_BUILTINS_ABORT()                                               \
  do {                                                                        \
    ++mac68k_test_trap_count;                                                  \
    longjmp(mac68k_test_trap, 1);                                              \
  } while (0)

#include "int64.c"
#include "bitops.c"
#include "overflow.c"

#define EXPECT_TRAP(expression)                                                \
  do {                                                                        \
    int expected_count = mac68k_test_trap_count + 1;                           \
    if (setjmp(mac68k_test_trap) == 0) {                                       \
      (void)(expression);                                                      \
      assert(!"expected checked-integer trap");                               \
    }                                                                         \
    assert(mac68k_test_trap_count == expected_count);                          \
  } while (0)

static void test_bit_operations(void) {
  assert(__clzsi2(0u) == 32);
  assert(__clzsi2(1u) == 31);
  assert(__clzsi2(UINT32_C(0x80000000)) == 0);
  assert(__ctzsi2(0u) == 32);
  assert(__ctzsi2(8u) == 3);
  assert(__popcountsi2(UINT32_C(0xf0f0f0f0)) == 16);
  assert(__paritysi2(UINT32_C(0xf0f0f0f1)) == 1);
  assert(__ffssi2(0u) == 0);
  assert(__ffssi2(8u) == 4);

  assert(__clzdi2(0u) == 64);
  assert(__clzdi2(UINT64_C(0x0000000100000000)) == 31);
  assert(__ctzdi2(0u) == 64);
  assert(__ctzdi2(UINT64_C(0x0000000100000000)) == 32);
  assert(__popcountdi2(UINT64_C(0xf0f0f0f00f0f0f0f)) == 32);
  assert(__paritydi2(UINT64_C(0x8000000000000001)) == 0);
  assert(__ffsdi2(0u) == 0);
  assert(__ffsdi2(UINT64_C(0x0000000100000000)) == 33);

  assert(__bswapsi2(UINT32_C(0x01234567)) == UINT32_C(0x67452301));
  assert(__bswapdi2(UINT64_C(0x0123456789abcdef)) ==
         UINT64_C(0xefcdab8967452301));
}

static void test_reporting_multiply(void) {
  int overflow = -1;

  assert(__mulosi4(46340, 46340, &overflow) == 2147395600);
  assert(overflow == 0);
  assert((uint32_t)__mulosi4(INT32_MAX, 2, &overflow) ==
         UINT32_C(0xfffffffe));
  assert(overflow == 1);
  assert(__mulosi4(INT32_MIN, -1, &overflow) == INT32_MIN);
  assert(overflow == 1);

  assert(__mulodi4(INT64_C(3037000499), INT64_C(3037000499), &overflow) ==
         INT64_C(9223372030926249001));
  assert(overflow == 0);
  (void)__mulodi4(INT64_C(3037000500), INT64_C(3037000500), &overflow);
  assert(overflow == 1);
  assert(__mulodi4(INT64_MIN, -1, &overflow) == INT64_MIN);
  assert(overflow == 1);
}

static void test_checked_operations(void) {
  assert(__addvsi3(19, 23) == 42);
  assert(__subvsi3(100, 58) == 42);
  assert(__mulvsi3(6, 7) == 42);
  assert(__negvsi2(-42) == 42);
  assert(__absvsi2(-42) == 42);

  assert(__addvdi3(INT64_C(19), INT64_C(23)) == INT64_C(42));
  assert(__subvdi3(INT64_C(100), INT64_C(58)) == INT64_C(42));
  assert(__mulvdi3(INT64_C(6), INT64_C(7)) == INT64_C(42));
  assert(__negvdi2(INT64_C(-42)) == INT64_C(42));
  assert(__absvdi2(INT64_C(-42)) == INT64_C(42));

  EXPECT_TRAP(__addvsi3(INT32_MAX, 1));
  EXPECT_TRAP(__subvsi3(INT32_MIN, 1));
  EXPECT_TRAP(__mulvsi3(INT32_MAX, 2));
  EXPECT_TRAP(__negvsi2(INT32_MIN));
  EXPECT_TRAP(__absvsi2(INT32_MIN));

  EXPECT_TRAP(__addvdi3(INT64_MAX, 1));
  EXPECT_TRAP(__subvdi3(INT64_MIN, 1));
  EXPECT_TRAP(__mulvdi3(INT64_MAX, 2));
  EXPECT_TRAP(__negvdi2(INT64_MIN));
  EXPECT_TRAP(__absvdi2(INT64_MIN));
}

int main(void) {
  test_bit_operations();
  test_reporting_multiply();
  test_checked_operations();
  return 0;
}
