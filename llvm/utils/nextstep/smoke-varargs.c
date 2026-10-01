// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Original-SDK argument transfer acceptance; floating arithmetic is separate.
#include <stdarg.h>
#include <stdio.h>

__attribute__((noinline))
int check_mixed(int tag, double anchor, const char *fixed, ...) {
  va_list ap;
  volatile union {
    double value;
    unsigned words[2];
  } anchor_bits, real_bits;
  int small;
  const char *pointer;
  double real;
  long word;
  va_start(ap, fixed);
  small = va_arg(ap, int);
  pointer = va_arg(ap, const char *);
  real = va_arg(ap, double);
  word = va_arg(ap, long);
  va_end(ap);
  anchor_bits.value = anchor;
  real_bits.value = real;
  if (tag != 17 || anchor_bits.words[0] != 0x40040000U ||
      anchor_bits.words[1] != 0 || fixed[0] != 'F')
    return 1;
  if (small != -123 || pointer[0] != 'V' ||
      real_bits.words[0] != 0x400a0000U || real_bits.words[1] != 0 ||
      word != 0x12345678L)
    return 2;
  va_start(ap, fixed);
  small = va_arg(ap, int);
  va_end(ap);
  return small == -123 ? 0 : 3;
}

__attribute__((noinline))
int check_after_small(unsigned char lead, short second, ...) {
  va_list ap;
  int value;
  va_start(ap, second);
  value = va_arg(ap, int);
  va_end(ap);
  return lead == 7 && second == -11 && value == 456 ? 0 : 4;
}

int main(int argc, char **argv) {
  int result;
  if (argc != 1 || !argv)
    return 5;
  result = check_mixed(17, 2.5, "FIXED", (short)-123, "VARARG", 3.25, 0x12345678L);
  if (result)
    return result;
  result = check_after_small(7, -11, 456);
  if (result)
    return result;
  if (printf("LLVM-NEXTSTEP-VARARGS-PASS argc=%d\n", argc) < 0)
    return 6;
  return 0;
}
