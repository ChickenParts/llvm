#include "strict-narrow-vectors.h"
typedef void (*narrow_fn)(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_dynamic(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_nearest(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_zero(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_down(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_up(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_away(unsigned, unsigned, unsigned *, unsigned *);
extern void call_narrow_loaded_observe(const void *, unsigned *, unsigned *,
                                       unsigned *);
extern void call_narrow_unused_snan(unsigned, unsigned);
int main(void) {
  const narrow_fn fixed[] = {call_narrow_nearest, call_narrow_zero,
                             call_narrow_down, call_narrow_up, call_narrow_away};
  for (unsigned m = 0; m < 4; ++m) {
    unsigned fpcr = 0x40 | (m << 4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned i = 0; i < sizeof(narrow_vectors) / sizeof(narrow_vectors[0]); ++i) {
      unsigned out, fpsr;
      call_narrow_dynamic(narrow_vectors[i].high, narrow_vectors[i].low, &out, &fpsr);
      if (out != narrow_vectors[i].result[m]) return 1 + m;
      for (unsigned k = 0; k < 5; ++k) {
        fixed[k](narrow_vectors[i].high, narrow_vectors[i].low, &out, &fpsr);
        if (out != narrow_vectors[i].result[k]) return 10 + k;
      }
    }
  }
  struct { unsigned hi, lo, expected, current, accrued, cc; } cases[] = {
    {0x36a00000,0,1,0x0800,0,0},
    {0x36900000,0,0,0x0a00,0x28,0x04000000},
    {0x380fffff,0xe0000000,0x00800000,0x0a00,0x28,0},
    {0x47f00000,0,0x7f800000,0x1200,0x48,0x02000000},
    {0x7ff00000,1,0x7fc00000,0x4000,0x80,0x01000000},
    {0x7ff80000,1,0x7fc00000,0,0,0x01000000}
  };
  for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
    unsigned initial = 0x055a5510, observed, out, control;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    call_narrow_nearest(cases[i].hi,cases[i].lo,&out,&observed);
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
    if (out != cases[i].expected || (observed & 0xfffffff8) !=
        (cases[i].cc | 0x005a0010 | cases[i].current | cases[i].accrued) || control != 0x70)
      return 20 + i;
  }
  unsigned input[] = {0x7ff00000, 1}, before = 0, after = 0, out = 0;
  unsigned initial = 0;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
  call_narrow_loaded_observe(input, &before, &out, &after);
  if ((before & 0xff80) != 0 || out != 0x7fc00000 ||
      (after & 0xff80) != 0x4080)
    return 30;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
  call_narrow_unused_snan(input[0], input[1]);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(after) :: "memory");
  if ((after & 0xff80) != 0x4080)
    return 31;
  return 0;
}
