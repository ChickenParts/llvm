#include "strict-muldiv-vectors.h"
#include <stdio.h>
typedef void (*fn32)(unsigned,unsigned,unsigned *,unsigned *);
typedef void (*fn64)(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void strict_muldiv_observe(unsigned,unsigned,unsigned,unsigned,unsigned *);
extern void call_strict_f32_fmul_dynamic(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fmul_nearest(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fmul_zero(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fmul_down(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fmul_up(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fmul_away(unsigned,unsigned,unsigned *,unsigned *);
static fn32 f32_fmul[] = {call_strict_f32_fmul_dynamic,call_strict_f32_fmul_nearest,call_strict_f32_fmul_zero,call_strict_f32_fmul_down,call_strict_f32_fmul_up,call_strict_f32_fmul_away};
extern void call_strict_f32_fdiv_dynamic(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fdiv_nearest(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fdiv_zero(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fdiv_down(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fdiv_up(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fdiv_away(unsigned,unsigned,unsigned *,unsigned *);
static fn32 f32_fdiv[] = {call_strict_f32_fdiv_dynamic,call_strict_f32_fdiv_nearest,call_strict_f32_fdiv_zero,call_strict_f32_fdiv_down,call_strict_f32_fdiv_up,call_strict_f32_fdiv_away};
extern void call_strict_f64_fmul_dynamic(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fmul_nearest(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fmul_zero(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fmul_down(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fmul_up(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fmul_away(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
static fn64 f64_fmul[] = {call_strict_f64_fmul_dynamic,call_strict_f64_fmul_nearest,call_strict_f64_fmul_zero,call_strict_f64_fmul_down,call_strict_f64_fmul_up,call_strict_f64_fmul_away};
extern void call_strict_f64_fdiv_dynamic(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fdiv_nearest(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fdiv_zero(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fdiv_down(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fdiv_up(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fdiv_away(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
static fn64 f64_fdiv[] = {call_strict_f64_fdiv_dynamic,call_strict_f64_fdiv_nearest,call_strict_f64_fdiv_zero,call_strict_f64_fdiv_down,call_strict_f64_fdiv_up,call_strict_f64_fdiv_away};
int main(void) {
  const unsigned precisions[]={0,0x40,0x80};
  for (unsigned p=0;p<3;++p) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=precisions[p] | (m<<4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned w=0;w<2;++w) {
      unsigned count=w?sizeof(strict_f64_vectors)/sizeof(strict_f64_vectors[0]):sizeof(strict_f32_vectors)/sizeof(strict_f32_vectors[0]);
      for (unsigned i=0;i<count;++i) for (unsigned op=0;op<2;++op) for (unsigned mode=0;mode<6;++mode) {
        unsigned out[2]={0,0},fpsr;
        unsigned long long a=w?strict_f64_vectors[i].a:strict_f32_vectors[i].a;
        unsigned long long b=w?strict_f64_vectors[i].b:strict_f32_vectors[i].b;
        unsigned index=mode?mode-1:m;
        unsigned long long expected=w?strict_f64_vectors[i].expected[op][index]:strict_f32_vectors[i].expected[op][index];
        if(w) (op?f64_fdiv:f64_fmul)[mode](a>>32,a,b>>32,b,out,&fpsr);
        else (op?f32_fdiv:f32_fmul)[mode](a,b,out,&fpsr);
        unsigned long long got=w?((unsigned long long)out[0]<<32)|out[1]:out[0];
        if(got!=expected) { printf("w=%u p=%u m=%u i=%u op=%u mode=%u got=%08x%08x expected=%08x%08x\n",w,p,m,i,op,mode,(unsigned)(got>>32),(unsigned)got,(unsigned)(expected>>32),(unsigned)expected); return 1; }
      }
    }
  }
  const unsigned cases[][5]={{0x3f800000,0,1,0x7f800000,0x0410},{0,0,1,0x7fc00000,0x2080},{0x7f800000,0,0,0x7fc00000,0x2080},{0x7f812345,0x3f800000,0,0x7fc12345,0x4080},{1,0x3f000000,0,0,0x0a28},{0x7f7fffff,0x40000000,0,0x7f800000,0x1248}};
  for(unsigned i=0;i<sizeof(cases)/sizeof(cases[0]);++i) {
    unsigned zero=0,out,observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
    (cases[i][2]?f32_fdiv:f32_fmul)[1](cases[i][0],cases[i][1],&out,&observed);
    if(out!=cases[i][3] || (observed&0xfff8)!=cases[i][4]) return 2+i;
  }
  const unsigned cases64[][8]={{0x3ff00000,0,0,0,1,0x7ff00000,0,0x0410},{0x7ff00000,0,0,0,0,0x7ff80000,0,0x2080},{0x7ff00000,1,0x3ff00000,0,0,0x7ff80000,1,0x4080},{0,1,0x3fe00000,0,0,0,0,0x0a28},{0x7fefffff,0xffffffff,0x40000000,0,0,0x7ff00000,0,0x1248}};
  for(unsigned i=0;i<sizeof(cases64)/sizeof(cases64[0]);++i) {
    unsigned zero=0,out[2],observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
    (cases64[i][4]?f64_fdiv:f64_fmul)[1](cases64[i][0],cases64[i][1],cases64[i][2],cases64[i][3],out,&observed);
    if(out[0]!=cases64[i][5] || out[1]!=cases64[i][6] || (observed&0xfff8)!=cases64[i][7]) return 10+i;
  }
  unsigned zero=0,before=0,after;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  strict_muldiv_observe(0x7ff00000,1,0x3ff00000,0,&before);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(after) :: "memory");
  if((before&0xff80)!=0 || (after&0xff80)!=0x4080) return 20;
  return 0;
}
