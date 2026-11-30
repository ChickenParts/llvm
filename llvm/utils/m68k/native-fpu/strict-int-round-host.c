// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-int-round-vectors.h"
#include <stdio.h>
extern uint64_t __m68k_strict_int_round_bits(uint64_t, unsigned, unsigned,
                                             unsigned, unsigned *);
int main(void) {
  for (unsigned i = 0; i < vector_count; ++i) {
    unsigned flags = 99;
    uint64_t result = __m68k_strict_int_round_bits(
        vectors[i].bits, vectors[i].iw, vectors[i].ow, vectors[i].mode, &flags);
    if (flags != vectors[i].flags ||
        (flags != 2 && flags != 4 && result != vectors[i].result)) {
      fprintf(stderr, "integer-round vector %u failed\n", i);
      return 1;
    }
  }
  printf("PASS %u exact integer-round vectors\n", vector_count);
  return 0;
}
