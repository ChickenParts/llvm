// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <string.h>

extern int copy32(const void *, void *);
extern uint32_t load32_bits(const void *);

int main(void) {
  _Alignas(8) unsigned char input[16] = {0}, output[16] = {0};
  uint32_t snan = UINT32_C(0x7f800123), bits;
  uint32_t initial = 0x055a0010, status;
  memcpy(input + 1, &snan, 4);
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(initial) : "memory");
  bits = load32_bits(input + 1);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) : : "memory");
  if (bits != snan || status != initial)
    return 1;
  (void)copy32(input + 1, output + 1);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) : : "memory");
  memcpy(&bits, output + 1, 4);
  if (bits != snan || (status & 0xfff8) != 0x4090 || output[0] || output[5])
    return 2;
  return 0;
}
