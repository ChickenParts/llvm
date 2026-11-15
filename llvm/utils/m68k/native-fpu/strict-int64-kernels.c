#include <stdint.h>
#include <stdio.h>
#include "../../../../compiler-rt/lib/builtins/m68k/hard-float-int64.h"
#include "strict-int64-vectors.h"

int main(void) {
  for (unsigned i = 0; i < sizeof(int64_to_vectors) / sizeof(int64_to_vectors[0]); ++i) {
    unsigned inexact = 99;
    uint64_t bits = __m68k_i64_to_fp_bits(int64_to_vectors[i].input,
        int64_to_vectors[i].width, int64_to_vectors[i].mode,
        int64_to_vectors[i].is_signed, &inexact);
    if (bits != int64_to_vectors[i].bits || inexact != int64_to_vectors[i].inexact) {
      printf("int64-to vector %u: %016llx/%u expected %016llx/%u\n", i,
          (unsigned long long)bits, inexact,
          (unsigned long long)int64_to_vectors[i].bits, int64_to_vectors[i].inexact);
      return 1;
    }
  }
  for (unsigned i = 0; i < sizeof(int64_from_vectors) / sizeof(int64_from_vectors[0]); ++i) {
    unsigned flags = 99;
    uint64_t result = __m68k_fp_to_i64_bits(int64_from_vectors[i].bits,
        int64_from_vectors[i].width, int64_from_vectors[i].is_unsigned, &flags);
    if (result != int64_from_vectors[i].result || flags != int64_from_vectors[i].flags) {
      printf("int64-from vector %u: %016llx/%u expected %016llx/%u\n", i,
          (unsigned long long)result, flags,
          (unsigned long long)int64_from_vectors[i].result, int64_from_vectors[i].flags);
      return 2;
    }
  }
  return 0;
}
