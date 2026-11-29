// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-minmax-vectors.h"
#include <stdio.h>
extern uint32_t min32_bits(uint32_t, uint32_t);
extern uint64_t max64_bits(uint64_t, uint64_t);
extern uint32_t minimum32_bits(uint32_t, uint32_t);
extern uint32_t maximum32_bits(uint32_t, uint32_t);
extern uint64_t minimum64_bits(uint64_t, uint64_t);
extern uint64_t maximum64_bits(uint64_t, uint64_t);
extern uint32_t __m68k_strict_minmaxsf_raw(uint32_t, uint32_t, uint32_t);
extern uint64_t __m68k_strict_minmaxdf_raw(uint32_t, uint32_t, uint32_t,
                                           uint32_t, uint32_t);
extern uint32_t __m68k_strict_minimumsf_raw(uint32_t, uint32_t);
extern uint32_t __m68k_strict_maximumsf_raw(uint32_t, uint32_t);
extern uint64_t __m68k_strict_minimumdf_raw(uint32_t, uint32_t, uint32_t, uint32_t);
extern uint64_t __m68k_strict_maximumdf_raw(uint32_t, uint32_t, uint32_t, uint32_t);
extern float minf(float, float), maxf(float, float);
extern double mind(double, double), maxd(double, double);
static unsigned condition(uint64_t bits, unsigned width) {
  unsigned f = width == 32 ? 23 : 52, e = width == 32 ? 8 : 11;
  uint64_t sign = UINT64_C(1) << (width - 1);
  uint64_t exp = ((UINT64_C(1) << e) - 1) << f;
  unsigned cc = bits & sign ? 0x08000000 : 0;
  if (!(bits & ~sign))
    cc |= 0x04000000;
  else if ((bits & exp) == exp)
    cc |= (bits & ((UINT64_C(1) << f) - 1)) ? 0x01000000 : 0x02000000;
  return cc;
}
int main(void) {
  for (unsigned i = 0; i < minmax_vector_count; ++i) {
    uint64_t a = minmax_vectors[i].a, b = minmax_vectors[i].b;
    unsigned width = minmax_vectors[i].width, max = minmax_vectors[i].max;
    unsigned initial_fpcr = 0x80 | ((i & 3) << 4), initial_fpsr = 0x005a5510;
    unsigned fpsr, fpcr;
    __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(initial_fpcr) : "memory");
    __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(initial_fpsr) : "memory");
    uint64_t result;
    if (width == 32)
      result = max < 2 ? __m68k_strict_minmaxsf_raw(a, b, max)
               : max == 2 ? __m68k_strict_minimumsf_raw(a, b)
                          : __m68k_strict_maximumsf_raw(a, b);
    else
      result = max < 2 ? __m68k_strict_minmaxdf_raw(a >> 32, a, b >> 32, b, max)
               : max == 2 ? __m68k_strict_minimumdf_raw(a >> 32, a, b >> 32, b)
                          : __m68k_strict_maximumdf_raw(a >> 32, a, b >> 32, b);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    unsigned invalid = minmax_vectors[i].invalid;
    if (result != minmax_vectors[i].result || fpcr != initial_fpcr ||
        (fpsr & 0x0f000000) != condition(result, width) ||
        (fpsr & 0x00ff0000) != (initial_fpsr & 0x00ff0000) ||
        (fpsr & 0xff00) != (invalid ? 0x4000 : 0) ||
        (fpsr & 0xff) != ((initial_fpsr & 0xff) | (invalid ? 0x80 : 0))) {
      fprintf(stderr, "guest vector %u result %llx expected %llx fpsr %x\n", i,
              (unsigned long long)result,
              (unsigned long long)minmax_vectors[i].result, fpsr);
      return 1;
    }
  }
  unsigned fpsr;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x10U) : "memory");
  uint32_t x = min32_bits(0x7f800001U, 0x3f800000U);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (x != 0x7fc00001U || (fpsr & 0xffff) != 0x4090)
    return 2;
  uint64_t y = max64_bits(UINT64_C(0x8000000000000000), 0);
  if (y != 0)
    return 3;
  if (minf(2.0f, 1.0f) != 1.0f || maxf(2.0f, 1.0f) != 2.0f ||
      mind(-4.0, 3.0) != -4.0 || maxd(-4.0, 3.0) != 3.0)
    return 4;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x10U) : "memory");
  x = minimum32_bits(0x3f800000U, 0x7fc00003U);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (x != 0x7fc00003U || (fpsr & 0xffff) != 0x10)
    return 5;
  x = maximum32_bits(0x3f800000U, 0x7f800001U);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (x != 0x7fc00001U || (fpsr & 0xffff) != 0x4090)
    return 6;
  if (minimum64_bits(UINT64_C(0x7ff8000000000003),
                     UINT64_C(0x3ff0000000000000)) !=
          UINT64_C(0x7ff8000000000003) ||
      maximum64_bits(UINT64_C(0x8000000000000000), 0) != 0)
    return 7;
  // The historical max selector treated every nonzero value as maxNum.
  if (__m68k_strict_minmaxsf_raw(0x3f800000U, 0x40000000U, 2) !=
          0x40000000U ||
      __m68k_strict_minmaxdf_raw(0x3ff00000U, 0, 0x40000000U, 0, 3) !=
          UINT64_C(0x4000000000000000))
    return 8;
  printf("PASS %u strict minmax vectors, IR and C ABI\n", minmax_vector_count);
  return 0;
}
