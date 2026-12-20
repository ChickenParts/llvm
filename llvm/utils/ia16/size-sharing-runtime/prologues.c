// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern int use(int,int,int,int,int);
#define FUNC(N)                                                               \
  __attribute__((noinline, section(".text.kernel.core")))                      \
  int f##N(int a, int b, int c, int d, int e) {                                \
    return use(a + N, b, c, d, e) + a*b + c*d + e;                              \
  }
FUNC(1) FUNC(2) FUNC(3) FUNC(4) FUNC(5) FUNC(6) FUNC(7) FUNC(8) FUNC(9) FUNC(10)
