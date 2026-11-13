typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
extern void strict_unsigned_unused(unsigned);
extern float strict_unsigned(unsigned);
extern float strict_signed(int);
extern double strict_unsigned_double(unsigned);
extern double strict_signed_double(int);
#include "strict-int-vectors.h"
int main(void) {
  unsigned status, mode;
  F f; D d;
  mode = 0x30; status = 0;
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
  strict_unsigned_unused(16777217U);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  if (!(status & 8)) return 1;
  f.f = strict_unsigned(16777217U);
  if (f.u != 0x4b800001U) return 2;
  f.f = strict_signed(-16777217);
  if (f.u != 0xcb800000U) return 3;
  d.f = strict_unsigned_double(0xffffffffU);
  if (d.u != 0x41efffffffe00000ULL) return 4;
  mode = 0x20;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  f.f = strict_unsigned(0);
  if (f.u != 0) return 5;
  f.f = strict_signed(-16777217);
  if (f.u != 0xcb800001U) return 6;
  for (unsigned i = 0; i < sizeof(vectors) / sizeof(vectors[0]); ++i) {
    mode = vectors[i].mode; status = 0;
    __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
    f.f = strict_signed((int)vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (f.u != vectors[i].signed_bits || !!(status & 8) != vectors[i].signed_inexact) return 7;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    f.f = strict_unsigned(vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (f.u != vectors[i].unsigned_bits || !!(status & 8) != vectors[i].unsigned_inexact) return 8;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    d.f = strict_signed_double((int)vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (d.u != vectors[i].signed_double || (status & 8)) return 9;
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    d.f = strict_unsigned_double(vectors[i].input);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (d.u != vectors[i].unsigned_double || (status & 8)) return 10;
  }
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  return 0;
}
