// RUN: %clang_builtins %s %librt -o %t && %run %t
// REQUIRES: librt_has_popcounthi2

#include "int_lib.h"
#include <stdio.h>

COMPILER_RT_ABI int __popcounthi2(uint16_t a);

static const uint8_t NibblePopcount[16] = {0, 1, 1, 2, 1, 2, 2, 3,
                                           1, 2, 2, 3, 2, 3, 3, 4};

static int reference_popcount(uint16_t value) {
  return NibblePopcount[value & 0xf] + NibblePopcount[(value >> 4) & 0xf] +
         NibblePopcount[(value >> 8) & 0xf] +
         NibblePopcount[(value >> 12) & 0xf];
}

int main(void) {
  for (uint32_t value = 0; value <= UINT16_MAX; ++value) {
    int actual = __popcounthi2((uint16_t)value);
    int expected = reference_popcount((uint16_t)value);
    if (actual != expected) {
      printf("error in __popcounthi2(0x%X) = %d, expected %d\n",
             (unsigned)value, actual, expected);
      return 1;
    }
  }
  return 0;
}
