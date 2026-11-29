// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_mixed(uint32_t, uint32_t, int, uint32_t *);
static int check(uint32_t *o, uint32_t a, uint32_t b, uint32_t c) {
  return (o[0] & 0xffff0000U) != a || o[1] != b || o[2] != c;
}
int main(void) {
  for (unsigned m = 0; m < 4; ++m) {
    unsigned fpcr = 0x80 | (m << 4);
    for (unsigned choose = 0; choose < 2; ++choose) {
      uint32_t out[3], fpsr, after;
      __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                       :
                       : "d"(fpcr), "d"(0x005a0010U)
                       : "memory");
      capture_mixed(0x3fa00000U, 0x3e800000U, choose, out);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                       : "=d"(fpsr), "=d"(after)
                       :
                       : "memory");
      if (check(out, choose ? 0x40000000U : 0x3fff0000U,
                choose ? 0x80000000U : 0xa0000000U, 0) ||
          (fpsr & 0xffff) != 0x10 || after != fpcr)
        return 1;
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
      capture_mixed(0x7fc00123U, 0, choose, out);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
      if (check(out, 0x7fff0000U, 0xc0012300U, 0) || (fpsr & 0xffff) != 0x10)
        return 2;
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
      capture_mixed(0x7f800001U, 0, choose, out);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
      if (check(out, 0x7fff0000U, choose ? 0xc0000100U : 0x80000100U, 0) ||
          (fpsr & 0xffff) != (choose ? 0x90 : 0x4090)) {
        printf("FAIL m=%u choose=%u out=%08x/%08x/%08x fpsr=%08x\n", m, choose,
               out[0], out[1], out[2], fpsr);
        return 3;
      }
    }
  }
  puts("PASS unchanged mixed strict C case");
  return 0;
}
