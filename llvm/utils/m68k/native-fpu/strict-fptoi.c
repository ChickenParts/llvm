#include "strict-fptoi-vectors.h"
extern unsigned call_fptosi(unsigned, unsigned);
extern unsigned call_fptoui(unsigned, unsigned);
extern void call_fptosi_unused(unsigned, unsigned);
extern unsigned strict_fptosi_loaded(const void *);
extern unsigned strict_fptoui_loaded(const void *);
int main(void) {
  static const unsigned modes[] = {0, 0x10, 0x20, 0x30};
  for (unsigned m = 0; m < 4; ++m) {
    unsigned mode = modes[m];
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    for (unsigned i = 0; i < sizeof(vectors) / sizeof(vectors[0]); ++i) {
      unsigned status = 0x055a5510, control;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      unsigned result = call_fptosi(vectors[i].hi, vectors[i].lo);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(status), "=d"(control) :: "memory");
      if (result != vectors[i].si || (status & 0xfffffff8) != (0x055a0010 | vectors[i].sf | vectors[i].sc) || control != mode) return 1;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = call_fptoui(vectors[i].hi, vectors[i].lo);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(status), "=d"(control) :: "memory");
      if (result != vectors[i].ui || (status & 0xfffffff8) != (0x055a0010 | vectors[i].uf | vectors[i].uc) || control != mode) return 2;
      union { double align; unsigned words[2]; } input;
      input.words[0] = vectors[i].hi; input.words[1] = vectors[i].lo;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = strict_fptosi_loaded(&input);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors[i].si || (status & 0xfffffff8) != (0x055a0010 | vectors[i].sf | vectors[i].sc)) return 4;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = strict_fptoui_loaded(&input);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors[i].ui || (status & 0xfffffff8) != (0x055a0010 | vectors[i].uf | vectors[i].uc)) return 5;
    }
    unsigned status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    call_fptosi_unused(0x7ff80000U, 1);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (!(status & 0x80)) return 3;
  }
  unsigned mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  return 0;
}
