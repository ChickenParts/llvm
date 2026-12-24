//===-- hello.c - Standalone Win95 SDK acceptance -------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
#include <stdio.h>

constexpr int expected = 37;
static_assert(sizeof(void *) == 4, "PE32 target required");
static_assert(sizeof(uint64_t) == 8, "64-bit arithmetic required");

static volatile uint64_t dividend = UINT64_C(158913789989);
static volatile uint64_t divisor = UINT64_C(4294967297);
static volatile unsigned int stack_offset = 4096;

static int check_stack(void) {
  volatile unsigned char pages[8192];
  const unsigned int offset = stack_offset;
  if (offset == 0 || offset >= sizeof(pages) - 1)
    return 0;
  pages[0] = 0x4d;
  pages[offset] = 0x57;
  pages[sizeof(pages) - 1] = 0x33;
  return pages[0] == 0x4d && pages[offset] == 0x57 &&
         pages[sizeof(pages) - 1] == 0x33;
}

int main(void) {
  auto result = dividend / divisor;
  if (result != expected || !check_stack())
    return 11;
  if (printf("WIN95_SDK_OK %d\n", expected) <= 0 || fflush(stdout) != 0)
    return 12;
  return expected;
}
