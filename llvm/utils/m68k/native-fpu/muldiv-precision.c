#include "muldiv-vectors.h"
#include <stdio.h>
extern void call_mul_precision(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
extern void call_div_precision(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
typedef void (*call_fn)(unsigned,unsigned,unsigned,unsigned,unsigned *,unsigned *);
int main(void) {
  const unsigned precisions[] = {0,0x40,0x80};
  const unsigned rounding_modes[] = {3,0,1,2};
  call_fn calls[] = {call_mul_precision,call_div_precision};
  for (unsigned p=0;p<3;++p) for (unsigned r=0;r<4;++r) {
    unsigned m=rounding_modes[r];
    unsigned mode=precisions[p] | (m<<4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    for (unsigned i=0;i<sizeof(f64_vectors)/sizeof(f64_vectors[0]);++i) for (unsigned op=0;op<2;++op) {
      unsigned initial=8, out[2], status, control;
      unsigned long long a=f64_vectors[i].a,b=f64_vectors[i].b, expected=f64_vectors[i].expected[op][m];
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
      calls[op](a>>32,a,b>>32,b,out,&status);
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (out[0]!=(unsigned)(expected>>32) || out[1]!=(unsigned)expected || !(status&8) || control!=mode) {
        printf("p=%u m=%u i=%u op=%u got=%08x%08x expected=%08x%08x fpsr=%08x fpcr=%08x\n",p,m,i,op,out[0],out[1],(unsigned)(expected>>32),(unsigned)expected,status,control);
        return 1;
      }
    }
    {
      unsigned out[2],status,control;
      unsigned long long expected=m==3 ? 0x002fffffffffffffULL : 0x002ffffffffffffeULL;
      unsigned initial=0;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
      call_mul_precision(0x001fffff,0xffffffff,0x3fffffff,0xffffffff,out,&status);
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (out[0]!=(unsigned)(expected>>32) || out[1]!=(unsigned)expected || !(status&8) || control!=mode) {
        printf("rounding mul p=%u m=%u got=%08x%08x expected=%08x%08x fpsr=%08x fpcr=%08x\n",p,m,out[0],out[1],(unsigned)(expected>>32),(unsigned)expected,status,control);
        return 8;
      }
      expected=(m==0 || m==3) ? 0x0010000000000001ULL : 0x0010000000000000ULL;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
      call_div_precision(0x00100000,0,0x3fefffff,0xffffffff,out,&status);
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (out[0]!=(unsigned)(expected>>32) || out[1]!=(unsigned)expected || !(status&8) || control!=mode) {
        printf("rounding div p=%u m=%u got=%08x%08x expected=%08x%08x fpsr=%08x fpcr=%08x\n",p,m,out[0],out[1],(unsigned)(expected>>32),(unsigned)expected,status,control);
        return 9;
      }
    }
    unsigned out[2],status,initial=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    call_mul_precision(0x000fffff,0xffffffff,0x3ff00000,0,out,&status);
    if (out[0]!=0x000fffff || out[1]!=0xffffffff) return 2;
    call_div_precision(0x000fffff,0xffffffff,0x3ff00000,0,out,&status);
    if (out[0]!=0x000fffff || out[1]!=0xffffffff) return 3;
    call_mul_precision(0x7ff80000,0x00001234,0,0,out,&status);
    if (out[0]!=0x7ff80000 || out[1]!=0x00001234) return 4;
    call_mul_precision(0x7ff00000,0,0,1,out,&status);
    if (out[0]!=0x7ff00000 || out[1]!=0) return 5;
    call_div_precision(0x7ff00000,0,0,1,out,&status);
    if (out[0]!=0x7ff00000 || out[1]!=0) return 6;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    call_mul_precision(0x7ff00000,0,0,0,out,&status);
    if ((out[0]&0x7ff80000)!=0x7ff80000 || !(status&0x80)) return 7;
  }
  return 0;
}
