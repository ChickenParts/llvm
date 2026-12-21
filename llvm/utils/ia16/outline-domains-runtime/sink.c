// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
static volatile unsigned calls;
__attribute__((noinline)) void sink(unsigned a, unsigned b, unsigned c,
                                    unsigned d) {
  calls ^= a + b + c + d;
}
