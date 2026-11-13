#include "strict-sqrt-vectors.h"
#include <stdio.h>
unsigned long long __m68k_strict_sqrt_finite_bits(unsigned long long, unsigned,
                                                  unsigned, unsigned *);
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
      }
  }
  return 0;
}
