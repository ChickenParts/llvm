#include "strict-fma-vectors.h"
#include <stdio.h>

extern unsigned __m68k_strict_fmasf_bits(unsigned, unsigned, unsigned, unsigned,
                                         unsigned *);
extern unsigned __m68k_strict_fmasf_raw(unsigned, unsigned, unsigned, unsigned);

static unsigned current_status(unsigned flags) {
  if (flags & 16)
    return 0x4000;
  if (flags & 8)
    return 0x2000;
  if (flags & 4)
    return 0x1200;
  if (flags & 2)
    return flags & 1 ? 0x0a00 : 0x0800;
  return flags & 1 ? 0x0200 : 0;
}

static unsigned accrued_status(unsigned flags) {
  if (flags & (16 | 8))
    return 0x80;
  if (flags & 4)
    return 0x48;
  if (flags & 2)
    return flags & 1 ? 0x28 : 0;
  return flags & 1 ? 0x08 : 0;
}

static int check(unsigned a, unsigned b, unsigned c, unsigned mode,
                 unsigned fpcr_mode, unsigned expected, unsigned flags,
                 unsigned index) {
  unsigned initial_fpcr = 0x80 | (fpcr_mode << 4);
  unsigned initial_fpsr = 0x055a5510;
  unsigned fpcr, fpsr;
  static const unsigned fpcr_modes[] = {1, 0, 3, 2};
  unsigned kernel_mode = mode == 5 ? fpcr_modes[fpcr_mode] : mode;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(initial_fpcr) : "memory");
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(initial_fpsr) : "memory");

  unsigned kernel_flags;
  unsigned kernel =
      __m68k_strict_fmasf_bits(a, b, c, kernel_mode, &kernel_flags);
  unsigned raw = __m68k_strict_fmasf_raw(a, b, c, mode);
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");

  if (kernel != expected || raw != expected || kernel_flags != flags ||
      fpcr != initial_fpcr || (fpsr & 0xff00) != current_status(flags) ||
      (fpsr & 0xff) != (0x10 | accrued_status(flags))) {
    fprintf(stderr,
            "vector=%u a=%08x b=%08x c=%08x mode=%u fpcr=%x result=%08x/%08x "
            "expected=%08x flags=%u/%u fpsr=%08x\n",
            index, a, b, c, mode, fpcr, kernel, raw, expected, kernel_flags,
            flags, fpsr);
    return 1;
  }
  return 0;
}

int main(void) {
  for (unsigned i = 0; i < fma_vector_count; ++i)
    if (check(fma_vectors[i].a, fma_vectors[i].b, fma_vectors[i].c,
              fma_vectors[i].mode, i & 3, fma_vectors[i].result,
              fma_vectors[i].flags, i))
      return 1;

  static const unsigned tie_result[] = {0x3f800000, 0x3f800000, 0x3f800000,
                                        0x3f800001};
  static const unsigned negative_tie_result[] = {0xbf800000, 0xbf800000,
                                                 0xbf800001, 0xbf800000};
  for (unsigned mode = 0; mode != 4; ++mode) {
    if (check(0x3f800000, 0x3f800000, 0x33800000, 5, mode, tie_result[mode], 1,
              fma_vector_count + mode))
      return 2;
    if (check(0xbf800000, 0x3f800000, 0xb3800000, 5, mode,
              negative_tie_result[mode], 1, fma_vector_count + 4 + mode))
      return 3;
    if (check(0x3f800001, 0x3f7ffffe, 0xbf800000, 5, mode, 0xa8800000, 0,
              fma_vector_count + 8 + mode))
      return 4;
  }
  return 0;
}
