// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

extern int puts(const char *);

// Force a runtime 64-bit division on i386 and read a zero-initialized object.
static volatile uint64_t numerator = 0x100000001ULL;
static volatile uint64_t divisor = 3;
static volatile unsigned zero;

int main(void) {
  if (zero != 0 || numerator / divisor != 1431655765ULL)
    return 2;
  if (puts("Hello from LLVM libc on DOS32") < 0)
    return 3;
  return 37;
}
