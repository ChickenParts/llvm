#include "strict-int-vectors.h"
typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
extern float strict_unsigned(unsigned), strict_signed(int);
extern double strict_unsigned_double(unsigned), strict_signed_double(int);
extern void strict_int_sequence(unsigned,unsigned,unsigned *,unsigned *);
extern void strict_int_raw_signed(unsigned,unsigned *,unsigned *);
extern void strict_int_raw_unsigned(unsigned,unsigned *,unsigned *);
extern float strict_int_raw_return_up(unsigned,unsigned *,unsigned *);
extern unsigned strict_int_raw_phi(unsigned,unsigned,unsigned *,unsigned *);
int main(void) {
  const unsigned precisions[] = {0,0x40,0x80};
  for (unsigned p=0;p<3;++p) for (unsigned i=0;i<sizeof(vectors)/sizeof(vectors[0]);++i) {
    unsigned mode=precisions[p] | vectors[i].mode, status=0, control;
    F f; D d;
    __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
    f.f=strict_signed((int)vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(status), "=d"(control) :: "memory");
    if (f.u!=vectors[i].signed_bits || !!(status&8)!=vectors[i].signed_inexact || control!=mode) return 1;
    status=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    f.f=strict_unsigned(vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (f.u!=vectors[i].unsigned_bits || !!(status&8)!=vectors[i].unsigned_inexact) return 2;
    unsigned bits, mid, cc;
    status=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    strict_int_raw_signed(vectors[i].input,&bits,&mid);
    cc=(bits & 0x80000000U ? 0x08000000U : 0) | (bits == 0 ? 0x04000000U : 0);
    if (bits!=vectors[i].signed_bits || !!(mid&8)!=vectors[i].signed_inexact || (mid&0x0f000000U)!=cc) return 6;
    status=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    strict_int_raw_unsigned(vectors[i].input,&bits,&mid);
    cc=bits == 0 ? 0x04000000U : 0;
    if (bits!=vectors[i].unsigned_bits || !!(mid&8)!=vectors[i].unsigned_inexact || (mid&0x0f000000U)!=cc) return 7;
    status=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    d.f=strict_signed_double((int)vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (d.u!=vectors[i].signed_double || (status&8)) return 3;
    status=0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    d.f=strict_unsigned_double(vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (d.u!=vectors[i].unsigned_double || (status&8)) return 4;
  }
  for (unsigned p=0;p<3;++p) for (unsigned m=0;m<4;++m) {
    unsigned fpcr=precisions[p]|(m<<4), zero=0, exact=0, inexact=0;
    __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(fpcr), "d"(zero) : "memory");
    strict_int_sequence(16777217,42,&exact,&inexact);
    if ((exact&0xfff8)!=0x0008 || (inexact&0xfff8)!=0x0208) return 5;
    unsigned converted=0, mid=0; F returned;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
    returned.f=strict_int_raw_return_up(16777217,&converted,&mid);
    if (returned.u!=0x4b800001U || converted!=16777218U || (mid&0xfff8)!=0x0208) return 8;
    for (unsigned pick=0;pick<2;++pick) {
      unsigned bits=0, status=0;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
      converted=strict_int_raw_phi(pick,16777217,&bits,&status);
      if (bits!=(pick ? 0x4b800001U : 0x4b800000U) ||
          converted!=(pick ? 16777218U : 16777216U) || (status&0xfff8)!=0x0208) return 9;
    }
  }
  return 0;
}
