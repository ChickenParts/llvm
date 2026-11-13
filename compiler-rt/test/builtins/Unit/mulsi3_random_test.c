// RUN: %clang_builtins %s %librt -o %t && %run %t
// REQUIRES: librt_has_mulsi3

#include "int_lib.h"

COMPILER_RT_ABI su_int __mulsi3(su_int a, su_int b);

// Avoid multiplication in the oracle: on targets without a native 32-bit
// multiply it would call the very helper under test.
__attribute__((noinline, optnone)) static su_int reference(su_int a, su_int b) {
  su_int result = 0;
  for (unsigned i = 0; i != 32; ++i) {
    if (b & 1)
      result += a;
    a <<= 1;
    b >>= 1;
  }
  return result;
}

int main(void) {
  static const su_int edges[] = {0,          1,         2,       0x7fff,
                                 0x8000,     0xffff,    0x10000, 0x7fffffff,
                                 0x80000000, 0xffffffff};
  for (unsigned i = 0; i != sizeof(edges) / sizeof(edges[0]); ++i)
    for (unsigned j = 0; j != sizeof(edges) / sizeof(edges[0]); ++j)
      if (__mulsi3(edges[i], edges[j]) != reference(edges[i], edges[j]))
        return 1;
  su_int x = 0x31415926, y = 0x27182818;
  for (unsigned i = 0; i != 10000; ++i) {
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    y ^= y << 13;
    y ^= y >> 17;
    y ^= y << 5;
    if (__mulsi3(x, y) != reference(x, y))
      return 2;
  }
  return 0;
}
