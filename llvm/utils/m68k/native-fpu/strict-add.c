#include "strict-add-vectors.h"
#include <stdio.h>
typedef void (*fn32)(unsigned,unsigned,unsigned *,unsigned *);
typedef void (*fn64)(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void strict_add_observe(unsigned,unsigned,unsigned,unsigned,unsigned *);
extern void call_strict_f32_fadd_dynamic(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fadd_nearest(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fadd_zero(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fadd_down(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fadd_up(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fadd_away(unsigned,unsigned,unsigned *,unsigned *);
static fn32 f32_fadd[] = {call_strict_f32_fadd_dynamic,call_strict_f32_fadd_nearest,call_strict_f32_fadd_zero,call_strict_f32_fadd_down,call_strict_f32_fadd_up,call_strict_f32_fadd_away};
extern void call_strict_f32_fsub_dynamic(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fsub_nearest(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fsub_zero(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fsub_down(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fsub_up(unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f32_fsub_away(unsigned,unsigned,unsigned *,unsigned *);
static fn32 f32_fsub[] = {call_strict_f32_fsub_dynamic,call_strict_f32_fsub_nearest,call_strict_f32_fsub_zero,call_strict_f32_fsub_down,call_strict_f32_fsub_up,call_strict_f32_fsub_away};
extern void call_strict_f64_fadd_dynamic(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fadd_nearest(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fadd_zero(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fadd_down(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fadd_up(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fadd_away(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
static fn64 f64_fadd[] = {call_strict_f64_fadd_dynamic,call_strict_f64_fadd_nearest,call_strict_f64_fadd_zero,call_strict_f64_fadd_down,call_strict_f64_fadd_up,call_strict_f64_fadd_away};
extern void call_strict_f64_fsub_dynamic(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fsub_nearest(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fsub_zero(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fsub_down(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fsub_up(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_strict_f64_fsub_away(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
static fn64 f64_fsub[] = {call_strict_f64_fsub_dynamic,call_strict_f64_fsub_nearest,call_strict_f64_fsub_zero,call_strict_f64_fsub_down,call_strict_f64_fsub_up,call_strict_f64_fsub_away};
int main(void) {
  const unsigned precisions[] = {0, 0x40, 0x80};
  for (unsigned p=0;p<3;++p) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=precisions[p] | (m<<4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned w=0;w<2;++w) {
      unsigned count=w?sizeof(add64_vectors)/sizeof(add64_vectors[0]):sizeof(add32_vectors)/sizeof(add32_vectors[0]);
      for (unsigned i=0;i<count;++i) for (unsigned sub=0;sub<2;++sub) for (unsigned mode=0;mode<6;++mode) {
        unsigned out[2]={0,0}, fpsr;
        unsigned long long a=w?add64_vectors[i].a:add32_vectors[i].a;
        unsigned long long b=w?add64_vectors[i].b:add32_vectors[i].b;
        unsigned index=sub*5+(mode ? mode-1 : m);
        unsigned long long expected=w?add64_vectors[i].result[index]:add32_vectors[i].result[index];
        if (w) (sub?f64_fsub:f64_fadd)[mode](a>>32,a,b>>32,b,out,&fpsr);
        else (sub?f32_fsub:f32_fadd)[mode](a,b,out,&fpsr);
        unsigned long long got=w?((unsigned long long)out[0]<<32)|out[1]:out[0];
        if (got!=expected) {
          printf("w=%u m=%u i=%u sub=%u mode=%u a=%08x%08x b=%08x%08x got=%08x%08x expected=%08x%08x fpsr=%08x\n",w,m,i,sub,mode,(unsigned)(a>>32),(unsigned)a,(unsigned)(b>>32),(unsigned)b,(unsigned)(got>>32),(unsigned)got,(unsigned)(expected>>32),(unsigned)expected,fpsr);
          return 1+w*12+sub*6+mode;
        }
      }
    }
  }
  const unsigned input[][4] = {
    {0x7f812345,0x3f800000,0x7fc12345,0x4080},
    {0x7fc12345,0x3f800000,0x7fc12345,0},
    {0x7f800000,0xff800000,0x7fc00000,0x2080},
    {0x7f7fffff,0x7f7fffff,0x7f800000,0x1248},
    {0x00000001,0x00000000,0x00000001,0x0800}
  };
  for (unsigned i=0;i<sizeof(input)/sizeof(input[0]);++i) {
    unsigned initial=0, out, observed, control;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    f32_fadd[1](input[i][0],input[i][1],&out,&observed);
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
    if (out!=input[i][2] || (observed & 0xfff8)!=input[i][3] || control!=0xb0)
      return 30+i;
  }
  const unsigned input64[][7] = {
    {0x7ff00000,1,0x3ff00000,0,0x7ff80000,1,0x4080},
    {0x7ff00000,0,0xfff00000,0,0x7ff80000,0,0x2080},
    {0x7fefffff,0xffffffff,0x7fefffff,0xffffffff,0x7ff00000,0,0x1248},
    {0,1,0,0,0,1,0x0800},
    {0x3ff00000,0,0x3ca00000,0,0x3ff00000,0,0x0208}
  };
  for (unsigned i=0;i<sizeof(input64)/sizeof(input64[0]);++i) {
    unsigned initial=0, out[2], observed, control;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    f64_fadd[1](input64[i][0],input64[i][1],input64[i][2],input64[i][3],out,&observed);
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
    if (out[0]!=input64[i][4] || out[1]!=input64[i][5] ||
        (observed & 0xfff8)!=input64[i][6] || control!=0xb0) return 45+i;
  }
  unsigned zero=0,before=0,after;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  strict_add_observe(0x7ff00000,1,0x3ff00000,0,&before);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(after) :: "memory");
  if ((before & 0xff80)!=0 || (after & 0xff80)!=0x4080) return 40;
  return 0;
}
