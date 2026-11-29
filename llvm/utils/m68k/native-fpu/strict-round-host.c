// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-round-vectors.h"
#include <stdio.h>
extern uint64_t __m68k_strict_round_bits(uint64_t, unsigned, unsigned, unsigned,
                                         unsigned *);
int main(void) {
  for (unsigned i = 0; i < round_vector_count; ++i) {
    unsigned flags = 99;
    uint64_t result = __m68k_strict_round_bits(
        round_vectors[i].input, round_vectors[i].width, round_vectors[i].mode,
        round_vectors[i].operation, &flags);
    if (result != round_vectors[i].result || flags != round_vectors[i].flags) {
      fprintf(stderr, "round vector %u failed\n", i);
      return 1;
    }
  }
  printf("PASS %u exact round vectors\n", round_vector_count);
  return 0;
}
