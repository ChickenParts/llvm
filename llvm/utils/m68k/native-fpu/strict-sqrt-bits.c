#include "strict-sqrt-vectors.h"
#include <stdio.h>
unsigned long long __m68k_strict_sqrt_finite_bits(unsigned long long, unsigned,
                                                  unsigned, unsigned *);
unsigned __m68k_strict_sqrtsf_word(unsigned, unsigned);
void __m68k_strict_sqrtdf_extended(unsigned, unsigned, unsigned, unsigned *);
int main(void) {
  const unsigned modes[] = {1, 0, 3, 2, 4};
  unsigned flags;
  if (__m68k_strict_sqrt_finite_bits(0x40800000, 32, 1, &flags) !=
          0x40000000 || flags != 0)
    return 2;
  if (__m68k_strict_sqrt_finite_bits(0x40000000, 32, 1, &flags) !=
          0x3fb504f3 || flags != 1)
    return 3;
  if (__m68k_strict_sqrt_finite_bits(0xbf800000, 32, 1, &flags) != 0 ||
      flags != 8)
    return 4;
  for (unsigned w = 0; w < 2; ++w) {
    unsigned count = w ? sizeof(sqrt64_vectors) / sizeof(sqrt64_vectors[0])
                       : sizeof(sqrt32_vectors) / sizeof(sqrt32_vectors[0]);
    for (unsigned i = 0; i < count; ++i)
      for (unsigned m = 0; m < 5; ++m) {
        unsigned flags;
        unsigned long long input =
            w ? sqrt64_vectors[i].input : sqrt32_vectors[i].input;
        unsigned long long expected =
            w ? sqrt64_vectors[i].result[m] : sqrt32_vectors[i].result[m];
        unsigned long long got = __m68k_strict_sqrt_finite_bits(
            input, w ? 64 : 32, modes[m], &flags);
        if (got != expected) {
          printf(
              "w=%u i=%u m=%u input=%08x%08x got=%08x%08x expected=%08x%08x\n",
              w, i, m, (unsigned)(input >> 32), (unsigned)input,
              (unsigned)(got >> 32), (unsigned)got, (unsigned)(expected >> 32),
              (unsigned)expected);
          return 1;
        }
        unsigned fpcr = 0x40 | (((m + 1) % 4) << 4);
        __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
        if (w) {
          unsigned ext[3];
          __m68k_strict_sqrtdf_extended(input >> 32, input, modes[m], ext);
          __asm__ volatile("fmove.x %1, %%fp0\n\tfmove.d %%fp0, %0"
                           : "=m"(got) : "m"(ext) : "fp0", "memory");
        } else {
          got = __m68k_strict_sqrtsf_word(input, modes[m]);
        }
        if (got != expected)
          return 5;
        if (m < 4) {
          fpcr = 0x40 | (m << 4);
          __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
          if (w) {
            unsigned ext[3];
            __m68k_strict_sqrtdf_extended(input >> 32, input, 5, ext);
            __asm__ volatile("fmove.x %1, %%fp0\n\tfmove.d %%fp0, %0"
                             : "=m"(got) : "m"(ext) : "fp0", "memory");
          } else {
            got = __m68k_strict_sqrtsf_word(input, 5);
          }
          if (got != expected)
            return 6;
        }
      }
  }
  static const struct { unsigned input, result, status; } special[] = {
      {0x80000000, 0x80000000, 0}, {0x7f800000, 0x7f800000, 0},
      {0xbf800000, 0x7fc00000, 0x2080}, {0xff800000, 0x7fc00000, 0x2080},
      {0x7f812345, 0x7fc12345, 0x4080}, {0xffc12345, 0xffc12345, 0},
      {0x40000000, 0x3fb504f3, 0x0208}};
  for (unsigned i = 0; i < sizeof(special) / sizeof(special[0]); ++i) {
    unsigned initial = 0x055a5510, observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    unsigned out = __m68k_strict_sqrtsf_word(special[i].input, 1);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(observed) :: "memory");
    if (out != special[i].result ||
        (observed & 0xfffffff8) != (0x055a0010 | special[i].status))
      return 7 + i;
  }
  return 0;
}
