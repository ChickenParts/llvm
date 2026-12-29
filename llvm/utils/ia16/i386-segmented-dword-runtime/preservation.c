// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

[[gnu::noinline]] static uint32_t mix(uint32_t a, uint32_t b) {
  uint32_t c = a ^ 0x12345678u, d = b + 0x9ABCDEF0u;
  uint32_t e = a * 5u, f = b ^ a;
  for (unsigned i = 0; i < 9; ++i) {
    c += d ^ e;
    d = (d << 3) + f;
    e ^= c >> 5;
    f += e;
  }
  return c + d + e + f;
}

[[gnu::noinline]] uint32_t count(uint32_t n) {
  uint32_t steps = 0;
  for (uint32_t i = 0; i < n && steps < 100; i += 0x400) {
    if (mix(i, n) == 1u && mix(n, i) == 2u)
      return 0;
    ++steps;
  }
  return steps;
}

volatile uint32_t sink;
extern void external(void);

[[gnu::noinline]] static void nested(uint32_t a, uint32_t b) {
  uint32_t x = a * 3, y = b ^ a, z = a + b;
  external();
  sink = x;
  external();
  sink = y;
  sink = z;
}

[[gnu::noinline]] uint32_t count_nested(uint32_t n) {
  uint32_t steps = 0;
  for (uint32_t i = 0; i != n && steps < 100; i += 0x400) {
    nested(i, n);
    nested(n, i);
    ++steps;
  }
  return steps;
}
