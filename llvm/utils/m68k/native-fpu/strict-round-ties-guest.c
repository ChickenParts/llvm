// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
#include <string.h>
extern float ties_roundf(float), ties_evenf(float);
extern double ties_round(double), ties_even(double);
extern uint32_t round32_bits(uint32_t), roundeven32_bits(uint32_t);
extern uint64_t round64_bits(uint64_t), roundeven64_bits(uint64_t);
static uint32_t bitsf(float x) {
  uint32_t r;
  memcpy(&r, &x, 4);
  return r;
}
static uint64_t bitsd(double x) {
  uint64_t r;
  memcpy(&r, &x, 8);
  return r;
}
int main(void) {
  for (unsigned m = 0; m != 4; ++m) {
    unsigned fpcr = 0x80 | (m << 4), fpsr, after;
    __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                     :
                     : "d"(fpcr), "d"(0x005a0010U)
                     : "memory");
    if (bitsf(ties_roundf(-0.5f)) != 0xbf800000U ||
        bitsf(ties_evenf(-0.5f)) != 0x80000000U ||
        bitsf(ties_roundf(2.5f)) != 0x40400000U ||
        bitsf(ties_evenf(2.5f)) != 0x40000000U ||
        bitsd(ties_round(-0.5)) != UINT64_C(0xbff0000000000000) ||
        bitsd(ties_even(-0.5)) != UINT64_C(0x8000000000000000) ||
        bitsd(ties_round(2.5)) != UINT64_C(0x4008000000000000) ||
        bitsd(ties_even(2.5)) != UINT64_C(0x4000000000000000))
      return 1;
    __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                     : "=d"(fpsr), "=d"(after)
                     :
                     : "memory");
    if ((fpsr & 0xffff) != 0x10 || after != fpcr)
      return 2;
    if (round32_bits(0x40200000U) != 0x40400000U ||
        roundeven32_bits(0x40200000U) != 0x40000000U ||
        round64_bits(UINT64_C(0x4004000000000000)) !=
            UINT64_C(0x4008000000000000) ||
        roundeven64_bits(UINT64_C(0x4004000000000000)) !=
            UINT64_C(0x4000000000000000))
      return 3;
    __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
    if (roundeven32_bits(0x7f800001U) != 0x7fc00001U)
      return 4;
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
    if ((fpsr & 0xffff) != 0x4090)
      return 5;
  }
  puts("PASS constrained round and roundeven C/IR and status");
  return 0;
}
