extern void __m68k_strict_raise_tiny_exact(void);
extern void __m68k_strict_raise_tiny_inexact(void);
extern void __m68k_strict_raise_overflow(void);
int main(void) {
  void (*const raisers[])(void) = {__m68k_strict_raise_tiny_exact,
                                  __m68k_strict_raise_tiny_inexact,
                                  __m68k_strict_raise_overflow};
  const unsigned current[] = {0x0800, 0x0a00, 0x1200};
  const unsigned accrued[] = {0, 0x28, 0x48};
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x40 | (mode << 4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned i = 0; i < 3; ++i) {
      unsigned fpsr = 0x055a5580, observed, control;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(fpsr) : "memory");
      raisers[i]();
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                       : "=d"(observed), "=d"(control) :: "memory");
      if ((observed & 0xfffffff8) != (0x055a0080 | current[i] | accrued[i]) ||
          control != fpcr)
        return 1 + mode * 3 + i;
    }
  }
  return 0;
}
