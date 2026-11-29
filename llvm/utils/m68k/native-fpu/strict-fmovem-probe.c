// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
static int probe(int ordinary) {
  uint32_t input[3] = {0x7fff0000, 0x80000000, 0x800}, output[3] = {0}, fpsr,
           fpcr;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(0xb0U) : "memory");
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a5510U) : "memory");
  if (ordinary) {
    __asm__ volatile("fmove.x (%0), %%fp0\n\tfmovem.x %%fp0, (%1)"
                     :
                     : "a"(input), "a"(output)
                     : "fp0", "memory");
  } else {
    __asm__ volatile("fmovem.x (%0), %%fp0\n\tfmovem.x %%fp0, (%1)"
                     :
                     : "a"(input), "a"(output)
                     : "fp0", "memory");
  }
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr));
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr));
  printf("%s: %08x %08x %08x fpsr=%08x fpcr=%08x\n",
         ordinary ? "fmove" : "fmovem", output[0], output[1], output[2], fpsr,
         fpcr);
  return !ordinary &&
         (output[0] != input[0] || output[1] != input[1] ||
          output[2] != input[2] || fpsr != 0x005a5510 || fpcr != 0xb0);
}
int main(void) { return probe(0) || probe(1); }
