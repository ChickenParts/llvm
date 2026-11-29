// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-minmax-vectors.h"
#include <stdio.h>
extern uint64_t __m68k_strict_minmax_bits(uint64_t, uint64_t, unsigned,
                                          unsigned, unsigned *);
extern uint64_t __m68k_strict_minmax_ieee_bits(uint64_t, uint64_t, unsigned,
                                               unsigned, unsigned *);
int main(void) {
  for (unsigned i = 0; i < minmax_vector_count; ++i) {
    unsigned flags;
    uint64_t result = __m68k_strict_minmax_ieee_bits(
        minmax_vectors[i].a, minmax_vectors[i].b, minmax_vectors[i].width,
        minmax_vectors[i].max, &flags);
    if (result != minmax_vectors[i].result ||
        flags != minmax_vectors[i].invalid) {
      fprintf(stderr, "minmax host vector %u failed\n", i);
      return 1;
    }
  }
  unsigned flags;
  if (__m68k_strict_minmax_bits(0x3f800000, 0x40000000, 32, 2, &flags) !=
          0x40000000 || flags)
    return 2;
  printf("PASS %u minmax host vectors\n", minmax_vector_count);
  return 0;
}
