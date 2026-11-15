#include <stdint.h>
#include <stdio.h>
#include "strict-rem-vectors.h"

extern uint64_t __m68k_strict_rem_bits(uint64_t, uint64_t, unsigned, unsigned *);

int main(void) {
  for (unsigned i = 0; i < sizeof(rem_vectors) / sizeof(rem_vectors[0]); ++i) {
    unsigned flags = ~0U;
    uint64_t result = __m68k_strict_rem_bits(
        rem_vectors[i].a, rem_vectors[i].b, rem_vectors[i].width, &flags);
    if (result != rem_vectors[i].result || flags != rem_vectors[i].flags) {
      fprintf(stderr, "remainder vector %u: bits %016llx expected %016llx, flags %u expected %u\n",
              i, (unsigned long long)result,
              (unsigned long long)rem_vectors[i].result, flags,
              rem_vectors[i].flags);
      return 1;
    }
    result = __m68k_strict_rem_bits(rem_vectors[i].b, rem_vectors[i].a,
                                    rem_vectors[i].width, &flags);
    if (result != rem_vectors[i].reverse || flags != rem_vectors[i].reverse_flags) {
      fprintf(stderr, "reversed remainder vector %u failed\n", i);
      return 1;
    }
  }
  return 0;
}
