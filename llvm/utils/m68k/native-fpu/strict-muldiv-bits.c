#include "strict-muldiv-vectors.h"
#include <stdio.h>
unsigned long long __m68k_strict_muldiv_finite_bits(unsigned long long,
                                                    unsigned long long,
                                                    unsigned, unsigned,
                                                    unsigned, unsigned *);
unsigned __m68k_strict_muldivsf_word(unsigned,unsigned,unsigned,unsigned);
void __m68k_strict_muldivdf_extended(unsigned,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned *);
int main(void) {
  const unsigned modes[] = {1, 0, 3, 2, 4};
  static const struct { unsigned a, b, op, result, flags; } cases[] = {
      {1, 0x3f000000, 0, 0, 3},
      {1, 0x40000000, 1, 0, 3},
      {1, 0x3f800000, 0, 1, 2},
      {0x7f7fffff, 0x40000000, 0, 0x7f800000, 5},
      {0x3f800000, 0x3f800000, 1, 0x3f800000, 0},
      {0, 0x3f800000, 0, 0, 8}};
  for (unsigned i=0; i<sizeof(cases)/sizeof(cases[0]); ++i) {
    unsigned flags;
    unsigned long long result=__m68k_strict_muldiv_finite_bits(
        cases[i].a,cases[i].b,32,1,cases[i].op,&flags);
    if (result!=cases[i].result || flags!=cases[i].flags) return 2;
  }
  for (unsigned w = 0; w < 2; ++w) {
    unsigned count =
        w ? sizeof(strict_f64_vectors) / sizeof(strict_f64_vectors[0])
          : sizeof(strict_f32_vectors) / sizeof(strict_f32_vectors[0]);
    for (unsigned i = 0; i < count; ++i)
      for (unsigned op = 0; op < 2; ++op)
        for (unsigned m = 0; m < 5; ++m) {
          unsigned flags;
          unsigned long long a =
              w ? strict_f64_vectors[i].a : strict_f32_vectors[i].a;
          unsigned long long b =
              w ? strict_f64_vectors[i].b : strict_f32_vectors[i].b;
          unsigned long long expected =
              w ? strict_f64_vectors[i].expected[op][m]
                : strict_f32_vectors[i].expected[op][m];
          unsigned long long got = __m68k_strict_muldiv_finite_bits(
              a, b, w ? 64 : 32, modes[m], op, &flags);
          if (got != expected) {
            printf("w=%u i=%u op=%u m=%u a=%08x%08x b=%08x%08x got=%08x%08x "
                   "expected=%08x%08x flags=%u\n",
                   w, i, op, m, (unsigned)(a >> 32), (unsigned)a,
                   (unsigned)(b >> 32), (unsigned)b, (unsigned)(got >> 32),
                   (unsigned)got, (unsigned)(expected >> 32),
                   (unsigned)expected, flags);
            return 1;
          }
          unsigned fpcr=0x40|(((m+1)%4)<<4);
          __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
          if (w) {
            unsigned ext[3];
            __m68k_strict_muldivdf_extended(a>>32,a,b>>32,b,modes[m],op,ext);
            __asm__ volatile("fmove.x %1, %%fp0\n\tfmove.d %%fp0, %0" : "=m"(got) : "m"(ext) : "fp0", "memory");
          } else got=__m68k_strict_muldivsf_word(a,b,modes[m],op);
          if (got!=expected) return 3;
          if (m<4) {
            fpcr=0x40|(m<<4);
            __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
            if (w) {
              unsigned ext[3];
              __m68k_strict_muldivdf_extended(a>>32,a,b>>32,b,5,op,ext);
              __asm__ volatile("fmove.x %1, %%fp0\n\tfmove.d %%fp0, %0" : "=m"(got) : "m"(ext) : "fp0", "memory");
            } else got=__m68k_strict_muldivsf_word(a,b,5,op);
            if (got!=expected) return 4;
          }
        }
  }
  static const struct { unsigned a,b,op,result,status; } special[] = {
    {0x3f800000,0,1,0x7f800000,0x0410},
    {0,0,1,0x7fc00000,0x2080},
    {0x7f800000,0,0,0x7fc00000,0x2080},
    {0x7f800000,0,1,0x7f800000,0},
    {0xff800000,0x3f800000,1,0xff800000,0},
    {0x3f800000,0xff800000,1,0x80000000,0},
    {0x7f812345,0x3f800000,0,0x7fc12345,0x4080},
    {0x7fc00001,0xff812345,1,0xffc12345,0x4080},
    {1,0x3f000000,0,0,0x0a28},
    {0x7f7fffff,0x40000000,0,0x7f800000,0x1248}
  };
  for (unsigned i=0;i<sizeof(special)/sizeof(special[0]);++i) {
    unsigned initial=0x055a5508, observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    unsigned got=__m68k_strict_muldivsf_word(special[i].a,special[i].b,1,special[i].op);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(observed) :: "memory");
    if(got!=special[i].result || (observed&0xfffffff8)!=(0x055a0008|special[i].status)) return 5+i;
  }
  return 0;
}
