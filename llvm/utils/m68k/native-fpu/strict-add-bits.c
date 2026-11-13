#include "strict-add-vectors.h"
#include <stdio.h>
unsigned long long __m68k_strict_add_finite_bits(unsigned long long,
                                                 unsigned long long, unsigned,
                                                 unsigned, unsigned,
                                                 unsigned *);
unsigned __m68k_strict_addsf_word(unsigned, unsigned, unsigned, unsigned);
void __m68k_strict_adddf_words(unsigned, unsigned, unsigned, unsigned, unsigned,
                               unsigned, unsigned *);
int main(void) {
  const unsigned modes[] = {1, 0, 3, 2, 4};
  static const struct {
    unsigned a, b, sub, result, flags;
  } cases[] = {
      {0x00800000, 0x007fffff, 1, 1, 2},
      {0x3f800000, 0x33800000, 0, 0x3f800000, 1},
      {0x7f7fffff, 0x7f7fffff, 0, 0x7f800000, 5},
      {0x7f800000, 0, 0, 0, 8},
  };
  for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
    unsigned flags;
    unsigned long long result = __m68k_strict_add_finite_bits(
        cases[i].a, cases[i].b, 32, 1, cases[i].sub, &flags);
    if (result != cases[i].result || flags != cases[i].flags)
      return 2;
  }
  for (unsigned w = 0; w < 2; ++w) {
    unsigned count = w ? sizeof(add64_vectors) / sizeof(add64_vectors[0])
                       : sizeof(add32_vectors) / sizeof(add32_vectors[0]);
    for (unsigned i = 0; i < count; ++i)
      for (unsigned sub = 0; sub < 2; ++sub)
        for (unsigned m = 0; m < 5; ++m) {
          unsigned flags;
          unsigned long long a = w ? add64_vectors[i].a : add32_vectors[i].a;
          unsigned long long b = w ? add64_vectors[i].b : add32_vectors[i].b;
          unsigned long long expected =
              w ? add64_vectors[i].result[sub * 5 + m]
                : add32_vectors[i].result[sub * 5 + m];
          unsigned long long got = __m68k_strict_add_finite_bits(
              a, b, w ? 64 : 32, modes[m], sub, &flags);
          if (got != expected) {
            printf("w=%u i=%u sub=%u mode=%u\n", w, i, sub, m);
            return 1;
          }
          unsigned fpcr = 0x40 | (((m + 1) % 4) << 4);
          __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
          if (w) {
            unsigned out[2];
            __m68k_strict_adddf_words(a >> 32, a, b >> 32, b, modes[m], sub,
                                      out);
            got = ((unsigned long long)out[0] << 32) | out[1];
          } else {
            got = __m68k_strict_addsf_word(a, b, modes[m], sub);
          }
          if (got != expected)
            return 3;
          if (m < 4) {
            fpcr = 0x40 | (m << 4);
            __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
            if (w) {
              unsigned out[2];
              __m68k_strict_adddf_words(a >> 32, a, b >> 32, b, 5, sub, out);
              got = ((unsigned long long)out[0] << 32) | out[1];
            } else {
              got = __m68k_strict_addsf_word(a, b, 5, sub);
            }
            if (got != expected)
              return 11;
          }
        }
  }
  static const struct {
    unsigned a, b, sub, result, current, accrued;
  } special[] = {
      {0x7fc12345, 0x3f800000, 0, 0x7fc12345, 0, 0},
      {0x7f812345, 0x3f800000, 0, 0x7fc12345, 0x4000, 0x80},
      {0x7fc00001, 0xff812345, 0, 0xffc12345, 0x4000, 0x80},
      {0x3f800000, 0xffc12345, 1, 0xffc12345, 0, 0},
      {0x7f800000, 0xff800000, 0, 0x7fc00000, 0x2000, 0x80},
      {0x7f800000, 0x7f800000, 1, 0x7fc00000, 0x2000, 0x80},
      {0x3f800000, 0xff800000, 1, 0x7f800000, 0, 0},
      {0x00800000, 0x007fffff, 1, 1, 0x0800, 0},
      {0x3f800000, 0x33800000, 0, 0x3f800000, 0x0200, 0x08},
      {0x7f7fffff, 0x7f7fffff, 0, 0x7f800000, 0x1200, 0x48},
  };
  for (unsigned i = 0; i < sizeof(special) / sizeof(special[0]); ++i) {
    unsigned initial = 0x055a5510, observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    unsigned out = __m68k_strict_addsf_word(special[i].a, special[i].b, 1,
                                            special[i].sub);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(observed) :: "memory");
    if (out != special[i].result ||
        (observed & 0xfffffff8) !=
            (0x055a0010 | special[i].current | special[i].accrued))
      return 4 + i;
  }
  return 0;
}
