#include "strict-width-vectors.h"
extern void call_strict_fpext(unsigned, void *, void *);
extern void call_strict_fpext_loaded(const void *, void *, void *);
extern void call_strict_fpext_unused(unsigned);
extern void call_strict_fpext_then_fptosi(unsigned);
int main(void) {
  static const unsigned modes[] = {0x40, 0x50, 0x60, 0x70};
  for (unsigned m = 0; m < 4; ++m) {
    unsigned mode = modes[m];
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    for (unsigned i = 0; i < sizeof(width_vectors) / sizeof(width_vectors[0]); ++i) {
      union { double align; unsigned words[2]; } out;
      unsigned status = 0x055a5510, observed = 0, control;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      call_strict_fpext(width_vectors[i].input, &out, &observed);
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (out.words[0] != width_vectors[i].high || out.words[1] != width_vectors[i].low ||
          (observed & 0x0ffffff8) != (width_vectors[i].condition | 0x005a0010 | width_vectors[i].current | width_vectors[i].accrued) || control != mode) return 1;
      unsigned bits = width_vectors[i].input;
      status = 0x055a5510; observed = 0;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      call_strict_fpext_loaded(&bits, &out, &observed);
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (out.words[0] != width_vectors[i].high || out.words[1] != width_vectors[i].low ||
          (observed & 0x0ffffff8) != (width_vectors[i].condition | 0x005a0010 | width_vectors[i].current | width_vectors[i].accrued) || control != mode) return 2;
    }
    unsigned status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    call_strict_fpext_unused(0x7f800001U);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if ((status & 0xff80) != 0x4080) return 3;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    call_strict_fpext_then_fptosi(0x7f800001U);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if ((status & 0xff80) != 0x4080) return 4;
  }
  unsigned mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  return 0;
}
