// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdio.h>

volatile unsigned char zero[65536];
volatile unsigned char initialized[65536] = {[0] = 0x31, [65535] = 0x42};
struct whole {
  unsigned char bytes[65535];
  unsigned char last;
};
volatile struct whole aggregate;
volatile unsigned char *last = &zero[65535UL];

int main(void) {
  if (((unsigned long)zero & 0xffffUL) ||
      ((unsigned long)initialized & 0xffffUL) ||
      ((unsigned long)&aggregate & 0xffffUL))
    return 1;
  if (zero[0] || zero[32768UL] || zero[65535UL] || aggregate.last)
    return 2;
  if (initialized[0] != 0x31 || initialized[32768UL] ||
      initialized[65535UL] != 0x42)
    return 3;
  zero[0] = 0x53;
  zero[32768UL] = 0x64;
  *last = 0x75;
  aggregate.last = 0x86;
  if (zero[0] != 0x53 || zero[32768UL] != 0x64 || zero[65535UL] != 0x75 ||
      aggregate.last != 0x86 || initialized[65535UL] != 0x42)
    return 4;
  puts("PASS 320");
  return 0;
}
