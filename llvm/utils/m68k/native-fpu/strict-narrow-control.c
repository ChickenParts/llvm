#include "strict-narrow-vectors.h"
#include <stdio.h>
int main(void) {
  for (unsigned m = 0; m < 4; ++m) {
    unsigned fpcr = m << 4;
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned i = 0; i < sizeof(narrow_vectors) / sizeof(narrow_vectors[0]); ++i) {
      unsigned input[2] = {narrow_vectors[i].high, narrow_vectors[i].low};
      unsigned output;
      if ((input[0] & 0x7ff00000) == 0x7ff00000 && ((input[0] & 0xfffff) || input[1])) continue;
      __asm__ volatile("fmove.d %1, %%fp0\n\tfmove.s %%fp0, %0" : "=m"(output) : "m"(input) : "fp0", "memory");
      if (output != narrow_vectors[i].result[m]) {
        printf("m=%u i=%u input=%08x%08x got=%08x expected=%08x\n", m, i, input[0], input[1], output, narrow_vectors[i].result[m]);
        return 1;
      }
    }
  }
  return 0;
}
