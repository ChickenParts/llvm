#include "strict-add-vectors.h"
#include <stdio.h>
int main(void) {
  for (unsigned w=0;w<2;++w) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=(w ? 0x80 : 0x40) | (m << 4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    unsigned count=w ? sizeof(add64_vectors)/sizeof(add64_vectors[0]) : sizeof(add32_vectors)/sizeof(add32_vectors[0]);
    for (unsigned i=0;i<count;++i) for (unsigned sub=0;sub<2;++sub) {
      if (!w) {
        unsigned a=add32_vectors[i].a,b=add32_vectors[i].b,out;
        if (sub) __asm__ volatile("fmove.s %1, %%fp0\n\tfmove.s %2, %%fp1\n\tfsub.x %%fp1, %%fp0\n\tfmove.s %%fp0, %0" : "=m"(out) : "m"(a), "m"(b) : "fp0", "fp1", "memory");
        else __asm__ volatile("fmove.s %1, %%fp0\n\tfmove.s %2, %%fp1\n\tfadd.x %%fp1, %%fp0\n\tfmove.s %%fp0, %0" : "=m"(out) : "m"(a), "m"(b) : "fp0", "fp1", "memory");
        if (out!=(unsigned)add32_vectors[i].result[sub*5+m]) { printf("32 m=%u i=%u sub=%u a=%08x b=%08x got=%08x expected=%08x\n",m,i,sub,a,b,out,(unsigned)add32_vectors[i].result[sub*5+m]); return 1; }
      } else {
        unsigned long long a=add64_vectors[i].a,b=add64_vectors[i].b,out;
        if (sub) __asm__ volatile("fmove.d %1, %%fp0\n\tfmove.d %2, %%fp1\n\tfsub.x %%fp1, %%fp0\n\tfmove.d %%fp0, %0" : "=m"(out) : "m"(a), "m"(b) : "fp0", "fp1", "memory");
        else __asm__ volatile("fmove.d %1, %%fp0\n\tfmove.d %2, %%fp1\n\tfadd.x %%fp1, %%fp0\n\tfmove.d %%fp0, %0" : "=m"(out) : "m"(a), "m"(b) : "fp0", "fp1", "memory");
        if (out!=add64_vectors[i].result[sub*5+m]) { printf("64 m=%u i=%u sub=%u\n",m,i,sub); return 2; }
      }
    }
  }
  return 0;
}
