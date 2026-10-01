// RUN: %clang_builtins %s %librt -o %t && %run %t
// REQUIRES: librt_has_popcounthi2

#include "int_lib.h"
#include <stdio.h>

COMPILER_RT_ABI int __popcounthi2(uint16_t a);

static int naive_popcount(uint16_t a) {
  int count = 0;
  for (; a; a >>= 1)
    count += a & 1;
  return count;
}

int main(void) {
  for (uint32_t value = 0; value <= UINT16_MAX; ++value) {
    int actual = __popcounthi2((uint16_t)value);
    int expected = naive_popcount((uint16_t)value);
    if (actual != expected) {
      printf("error in __popcounthi2(0x%X) = %d, expected %d\n",
             (unsigned)value, actual, expected);
      return 1;
    }
  }
  return 0;
}
