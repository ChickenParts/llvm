#include "strict-fptoi-vectors.h"
extern unsigned call_fptosi(unsigned, unsigned);
extern unsigned call_fptoui(unsigned, unsigned);
extern void call_fptosi_unused(unsigned, unsigned);
extern unsigned strict_fptosi_loaded(const void *);
extern unsigned strict_fptoui_loaded(const void *);
extern unsigned call_fptosi_float(unsigned);
extern unsigned call_fptoui_float(unsigned);
extern unsigned strict_fptosi_float_loaded(const void *);
extern unsigned strict_fptoui_float_loaded(const void *);
extern unsigned strict_fptosi_float_store(void *);
extern unsigned call_fptoi_double_multi(unsigned, unsigned);
extern unsigned call_fptoi_float_multi(unsigned);
extern unsigned strict_fptoi_float_multi_load(void *);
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
    for (unsigned i = 0; i < sizeof(vectors32) / sizeof(vectors32[0]); ++i) {
      unsigned status = 0x055a5510, bits = vectors32[i].bits;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      unsigned result = call_fptosi_float(bits);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors32[i].si || (status & 0xfffffff8) != (0x055a0010 | vectors32[i].sf | vectors32[i].sc)) return 6;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = call_fptoui_float(bits);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors32[i].ui || (status & 0xfffffff8) != (0x055a0010 | vectors32[i].uf | vectors32[i].uc)) return 7;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = strict_fptosi_float_loaded(&bits);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors32[i].si || (status & 0xfffffff8) != (0x055a0010 | vectors32[i].sf | vectors32[i].sc)) return 8;
      status = 0x055a5510;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      result = strict_fptoui_float_loaded(&bits);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (result != vectors32[i].ui || (status & 0xfffffff8) != (0x055a0010 | vectors32[i].uf | vectors32[i].uc)) return 9;
    }
    unsigned status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    call_fptosi_unused(0x7ff80000U, 1);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (!(status & 0x80)) return 3;
    unsigned before_store = 0x3fc00000U;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    unsigned old = strict_fptosi_float_store(&before_store);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (old != 1 || before_store != 0 || !(status & 8)) return 10;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    call_fptoi_float_multi(0x7f800001U);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if ((status & 0xff80) != 0x4080) return 11;
    call_fptoi_double_multi(0x7ff00000U, 1);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if ((status & 0xff80) != 0x4080) return 12;
    before_store = 0x3fc00000U;
    old = strict_fptoi_float_multi_load(&before_store);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (old != 2 || before_store != 0 || !(status & 8)) return 13;
  }
  unsigned mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  return 0;
}
