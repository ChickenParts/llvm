// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#define COMPARE(name, type, op)                                                 \
  __attribute__((noinline)) int name(type a, type b) { return a op b; }
COMPARE(ult32, unsigned long, <)
COMPARE(uge32, unsigned long, >=)
COMPARE(ugt32, unsigned long, >)
COMPARE(ule32, unsigned long, <=)
COMPARE(ne32, unsigned long, !=)
COMPARE(eq32, unsigned long, ==)
COMPARE(ne16, unsigned, !=)
COMPARE(eq16, unsigned, ==)

__attribute__((noinline))
unsigned long live32(unsigned long a, unsigned long b, volatile int *out) {
  int less = a < b;
  *out = less;
  if (less) return a;
  return b;
}
