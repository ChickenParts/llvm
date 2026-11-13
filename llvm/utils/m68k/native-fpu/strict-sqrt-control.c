#include "strict-sqrt-vectors.h"
#include <stdio.h>
int main(void) {
  for (unsigned w=0;w<2;++w) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=(w?0x80:0x40)|(m<<4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    unsigned count=w?sizeof(sqrt64_vectors)/sizeof(sqrt64_vectors[0]):sizeof(sqrt32_vectors)/sizeof(sqrt32_vectors[0]);
    for (unsigned i=0;i<count;++i) {
      if (!w) {
        unsigned input=sqrt32_vectors[i].input,out;
        __asm__ volatile("fmove.s %1, %%fp0\n\tfsqrt.x %%fp0, %%fp0\n\tfmove.s %%fp0, %0" : "=m"(out) : "m"(input) : "fp0", "memory");
        if (out!=(unsigned)sqrt32_vectors[i].result[m]) { printf("w=%u m=%u i=%u input=%08x got=%08x expected=%08x\n",w,m,i,input,out,(unsigned)sqrt32_vectors[i].result[m]); return 1; }
      } else {
        unsigned long long input=sqrt64_vectors[i].input,out;
        __asm__ volatile("fmove.d %1, %%fp0\n\tfsqrt.x %%fp0, %%fp0\n\tfmove.d %%fp0, %0" : "=m"(out) : "m"(input) : "fp0", "memory");
        if (out!=sqrt64_vectors[i].result[m]) { printf("w=%u m=%u i=%u\n",w,m,i); return 2; }
      }
    }
  }
  return 0;
}
