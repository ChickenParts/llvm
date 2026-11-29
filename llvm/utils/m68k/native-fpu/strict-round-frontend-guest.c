// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <string.h>
extern float test_ceilf(float), test_floorf(float), test_truncf(float);
extern float test_rintf(float), test_nearbyintf(float);
extern double test_ceil(double), test_floor(double), test_trunc(double);
extern double test_rint(double), test_nearbyint(double);
static uint32_t bitsf(float x) {
  uint32_t b;
  memcpy(&b, &x, 4);
  return b;
}
static uint64_t bitsd(double x) {
  uint64_t b;
  memcpy(&b, &x, 8);
  return b;
}
int main(void) {
  unsigned fpsr;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(0xb0U) : "memory");
  if (bitsf(test_ceilf(-0.5f)) != 0x80000000U ||
      bitsf(test_floorf(-0.5f)) != 0xbf800000U ||
      bitsf(test_truncf(-0.5f)) != 0x80000000U ||
      bitsd(test_ceil(-0.5)) != UINT64_C(0x8000000000000000) ||
      bitsd(test_floor(-0.5)) != UINT64_C(0xbff0000000000000) ||
      bitsd(test_trunc(-0.5)) != UINT64_C(0x8000000000000000))
    return 1;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0U) : "memory");
  uint32_t r = bitsf(test_rintf(1.5f));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (r != 0x40000000U || (fpsr & 0xff) != 0x08)
    return 2;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0U) : "memory");
  r = bitsf(test_nearbyintf(1.5f));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (r != 0x40000000U || (fpsr & 0xff) != 0)
    return 3;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0U) : "memory");
  uint64_t d = bitsd(test_rint(1.5));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (d != UINT64_C(0x4000000000000000) || (fpsr & 0xff) != 0x08)
    return 4;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0U) : "memory");
  d = bitsd(test_nearbyint(1.5));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (d != UINT64_C(0x4000000000000000) || (fpsr & 0xff) != 0)
    return 5;
  return 0;
}
