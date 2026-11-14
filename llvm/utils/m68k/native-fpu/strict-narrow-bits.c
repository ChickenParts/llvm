#include "strict-narrow-vectors.h"
#include <stdio.h>
unsigned __m68k_strict_truncdfsf_round(unsigned, unsigned, unsigned,
                                       unsigned *);
unsigned __m68k_strict_truncdfsf_word(unsigned, unsigned, unsigned);
int main(void) {
  const unsigned modes[] = {1, 0, 3, 2, 4};
  static const struct {
    unsigned hi, lo, mode, result, flags;
  } cases[] = {
      {0x36a00000, 0, 1, 0x00000001, 2},          /* Exact tiny. */
      {0x36900000, 0, 1, 0x00000000, 3},          /* Tiny and inexact. */
      {0x380fffff, 0xe0000000, 1, 0x00800000, 3}, /* Tiny before rounding. */
      {0x47f00000, 0, 0, 0x7f7fffff, 5},          /* Overflow toward zero. */
      {0x7ff00000, 1, 1, 0x7fc00000, 8},          /* Signaling NaN. */
      {0x7ff80000, 1, 1, 0x7fc00000, 0}           /* Quiet NaN. */
  };
  for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
    unsigned flags, out = __m68k_strict_truncdfsf_round(
                        cases[i].hi, cases[i].lo, cases[i].mode, &flags);
    if (out != cases[i].result || flags != cases[i].flags)
      return 2;
  }
  const unsigned current[] = {0x0800, 0x0a00, 0x0a00, 0x1200, 0x4000, 0};
  const unsigned accrued[] = {0, 0x28, 0x28, 0x48, 0x80, 0};
  for (unsigned m = 0; m < 4; ++m) {
    unsigned fpcr = 0x40 | (m << 4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
      unsigned fpsr = 0x055a5510, observed, control;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(fpsr) : "memory");
      unsigned out = __m68k_strict_truncdfsf_word(cases[i].hi, cases[i].lo,
                                                  cases[i].mode);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                       : "=d"(observed), "=d"(control) :: "memory");
      if (out != cases[i].result ||
          (observed & 0xfffffff8) != (0x055a0010 | current[i] | accrued[i]) ||
          control != fpcr)
        return 3 + i;
    }
    for (unsigned i = 0; i < sizeof(narrow_vectors) / sizeof(narrow_vectors[0]);
         ++i) {
      unsigned out = __m68k_strict_truncdfsf_word(
          narrow_vectors[i].high, narrow_vectors[i].low, 5);
      if (out != narrow_vectors[i].result[m])
        return 10 + m;
    }
  }
  for (unsigned i = 0; i < sizeof(narrow_vectors) / sizeof(narrow_vectors[0]);
       ++i)
    for (unsigned m = 0; m < 5; ++m) {
      unsigned flags,
          out = __m68k_strict_truncdfsf_round(
              narrow_vectors[i].high, narrow_vectors[i].low, modes[m], &flags);
      if (out != narrow_vectors[i].result[m]) {
        printf("case=%u mode=%u got=%08x expected=%08x\n", i, m, out,
               narrow_vectors[i].result[m]);
        return 1;
      }
    }
  return 0;
}
