// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

typedef unsigned long u32;

[[gnu::target("arch=i386"), gnu::noinline]]
static u32 callee(u32 a, u32 b, u32 c) {
  return a * b + c;
}

[[gnu::target("arch=i386")]]
u32 caller(u32 a, u32 b, u32 c, int k) {
  if (k)
    return callee(a, b, c);
  return callee(b, a, c) + 1;
}
