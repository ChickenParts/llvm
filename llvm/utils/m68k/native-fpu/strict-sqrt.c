#include "strict-sqrt-vectors.h"
#include <stdio.h>
typedef void (*fn32)(unsigned,unsigned *,unsigned *);
typedef void (*fn64)(unsigned,unsigned,unsigned *,unsigned *);
extern void strict_sqrt_observe(unsigned,unsigned,unsigned *);
extern void call_strict_f32_sqrt_dynamic(unsigned,unsigned *,unsigned *);
extern void call_strict_f32_sqrt_nearest(unsigned,unsigned *,unsigned *);
extern void call_strict_f32_sqrt_zero(unsigned,unsigned *,unsigned *);
extern void call_strict_f32_sqrt_down(unsigned,unsigned *,unsigned *);
extern void call_strict_f32_sqrt_up(unsigned,unsigned *,unsigned *);
extern void call_strict_f32_sqrt_away(unsigned,unsigned *,unsigned *);
static fn32 f32_sqrt[] = {call_strict_f32_sqrt_dynamic,call_strict_f32_sqrt_nearest,call_strict_f32_sqrt_zero,call_strict_f32_sqrt_down,call_strict_f32_sqrt_up,call_strict_f32_sqrt_away};
extern void call_strict_f64_sqrt_dynamic(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_sqrt_nearest(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_sqrt_zero(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_sqrt_down(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_sqrt_up(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_sqrt_away(unsigned,unsigned,unsigned *,unsigned *);
static fn64 f64_sqrt[] = {call_strict_f64_sqrt_dynamic,call_strict_f64_sqrt_nearest,call_strict_f64_sqrt_zero,call_strict_f64_sqrt_down,call_strict_f64_sqrt_up,call_strict_f64_sqrt_away};
int main(void) {
  const unsigned precisions[]={0,0x40,0x80};
  for (unsigned p=0;p<3;++p) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=precisions[p] | (m<<4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned w=0;w<2;++w) {
      unsigned count=w?sizeof(sqrt64_vectors)/sizeof(sqrt64_vectors[0]):sizeof(sqrt32_vectors)/sizeof(sqrt32_vectors[0]);
      for (unsigned i=0;i<count;++i) for (unsigned mode=0;mode<6;++mode) {
        unsigned out[2]={0,0}, fpsr;
        unsigned long long a=w?sqrt64_vectors[i].input:sqrt32_vectors[i].input;
        unsigned index=mode ? mode-1 : m;
        unsigned long long expected=w?sqrt64_vectors[i].result[index]:sqrt32_vectors[i].result[index];
        if (w) f64_sqrt[mode](a>>32,a,out,&fpsr);
        else f32_sqrt[mode](a,out,&fpsr);
        unsigned long long got=w?((unsigned long long)out[0]<<32)|out[1]:out[0];
        if (got!=expected) {
          printf("w=%u p=%u m=%u i=%u mode=%u got=%08x%08x expected=%08x%08x\n",w,p,m,i,mode,(unsigned)(got>>32),(unsigned)got,(unsigned)(expected>>32),(unsigned)expected);
          return 1;
        }
      }
    }
  }
  const unsigned cases[][3]={{0xbf800000,0x7fc00000,0x2080},{0xff800000,0x7fc00000,0x2080},{0x7f812345,0x7fc12345,0x4080},{0xffc12345,0xffc12345,0},{0x40000000,0x3fb504f3,0x0208}};
  for(unsigned i=0;i<sizeof(cases)/sizeof(cases[0]);++i) {
    unsigned zero=0,out,observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
    f32_sqrt[1](cases[i][0],&out,&observed);
    if(out!=cases[i][1] || (observed&0xfff8)!=cases[i][2]) return 2+i;
  }
  const unsigned cases64[][5]={{0xbff00000,0,0x7ff80000,0,0x2080},
    {0x7ff00000,1,0x7ff80000,1,0x4080},
    {0xfff81234,0x56789abc,0xfff81234,0x56789abc,0},
    {0x40000000,0,0x3ff6a09e,0x667f3bcd,0x0208}};
  for(unsigned i=0;i<sizeof(cases64)/sizeof(cases64[0]);++i) {
    unsigned zero=0,out[2],observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
    f64_sqrt[1](cases64[i][0],cases64[i][1],out,&observed);
    if(out[0]!=cases64[i][2] || out[1]!=cases64[i][3] ||
       (observed&0xfff8)!=cases64[i][4]) return 10+i;
  }
  unsigned zero=0,before=0,after;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  strict_sqrt_observe(0x7ff00000,1,&before);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(after) :: "memory");
  if ((before&0xff80)!=0 || (after&0xff80)!=0x4080) return 9;
  return 0;
}
