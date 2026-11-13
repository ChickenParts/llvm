#include "strict-add-vectors.h"
#include <stdio.h>
unsigned long long __m68k_strict_add_finite_bits(unsigned long long,
                                                 unsigned long long, unsigned,
                                                 unsigned, unsigned,
                                                 unsigned *);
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
        }
  }
  return 0;
}
