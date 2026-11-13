typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
extern void strict_unsigned_unused(unsigned);
extern float strict_unsigned(unsigned);
extern float strict_signed(int);
extern double strict_unsigned_double(unsigned);
extern double strict_signed_double(int);
extern float strict_static_signed_nearest(int), strict_static_signed_zero(int), strict_static_signed_up(int), strict_static_signed_down(int), strict_static_signed_away(int);
extern float strict_static_unsigned_nearest(unsigned), strict_static_unsigned_zero(unsigned), strict_static_unsigned_up(unsigned), strict_static_unsigned_down(unsigned), strict_static_unsigned_away(unsigned);
extern void strict_static_unsigned_unused(unsigned);
extern unsigned observe_static_signed_nearest(int, void *);
#include "strict-int-vectors.h"
static float static_signed(unsigned mode, int value) {
  switch (mode) {
  case 0: return strict_static_signed_nearest(value);
  case 0x10: return strict_static_signed_zero(value);
  case 0x20: return strict_static_signed_down(value);
  case 0x30: return strict_static_signed_up(value);
  default: return strict_static_signed_away(value);
  }
}
static float static_unsigned(unsigned mode, unsigned value) {
  switch (mode) {
  case 0: return strict_static_unsigned_nearest(value);
  case 0x10: return strict_static_unsigned_zero(value);
  case 0x20: return strict_static_unsigned_down(value);
  case 0x30: return strict_static_unsigned_up(value);
  default: return strict_static_unsigned_away(value);
  }
}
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
  for (unsigned env = 0; env < 4; ++env) {
    mode = (env << 4) | 0x40; // Nondefault FPCR precision is preserved too.
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    for (unsigned i = 0; i < sizeof(vectors) / sizeof(vectors[0]); ++i) {
      unsigned control;
      status = 0x10;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      f.f = static_signed(vectors[i].mode, (int)vectors[i].input);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(status), "=d"(control) :: "memory");
      if (f.u != vectors[i].signed_bits || (status & 0xf8) != (0x10 | (vectors[i].signed_inexact ? 8 : 0)) || control != mode) return 11;
      status = 0x10;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      f.f = static_unsigned(vectors[i].mode, vectors[i].input);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(status), "=d"(control) :: "memory");
      if (f.u != vectors[i].unsigned_bits || (status & 0xf8) != (0x10 | (vectors[i].unsigned_inexact ? 8 : 0)) || control != mode) return 12;
    }
    for (unsigned i = 0; i < sizeof(away_vectors) / sizeof(away_vectors[0]); ++i) {
      status = 0x10;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      f.f = static_signed(0x40, (int)away_vectors[i].input);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (f.u != away_vectors[i].signed_bits || (status & 0xf8) != (0x10 | (away_vectors[i].signed_inexact ? 8 : 0))) return 13;
      status = 0x10;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
      f.f = static_unsigned(0x40, away_vectors[i].input);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
      if (f.u != away_vectors[i].unsigned_bits || (status & 0xf8) != (0x10 | (away_vectors[i].unsigned_inexact ? 8 : 0))) return 14;
    }
    status = 0;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
    strict_static_unsigned_unused(16777217U);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    if (!(status & 8)) return 15;
  }
  mode = 0x30; status = 0x015a5510;
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
  unsigned observed, raw = observe_static_signed_nearest(-16777217, &observed);
  if (raw != 0xcb800000U || observed != 0x085a0218U) return 16;
  status = 0x015a5510;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
  raw = observe_static_signed_nearest(0, &observed);
  if (raw != 0 || observed != 0x045a0010U) return 17;
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  return 0;
}
