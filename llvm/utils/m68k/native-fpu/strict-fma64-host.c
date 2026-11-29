#include "strict-fma64-vectors.h"
#include "strict-fma-vectors.h"
#include <stdio.h>

extern uint32_t __m68k_strict_fmasf_bits(uint32_t, uint32_t, uint32_t,
                                         unsigned, unsigned *);
extern uint64_t __m68k_strict_fmadf_bits(uint32_t, uint32_t, uint32_t,
                                         uint32_t, uint32_t, uint32_t,
                                         unsigned, unsigned *);

static unsigned high_word(uint64_t bits) { return (unsigned)(bits >> 32); }
static unsigned low_word(uint64_t bits) { return (unsigned)bits; }

int main(void) {
  for (unsigned i = 0; i < fma_vector_count; ++i) {
    const typeof(fma_vectors[0]) *vector = &fma_vectors[i];
    unsigned flags = 0;
    uint32_t result = __m68k_strict_fmasf_bits(
        vector->a, vector->b, vector->c, vector->mode, &flags);
    if (result != vector->result || flags != vector->flags) {
      fprintf(stderr,
              "binary32 vector=%u a=%08x b=%08x c=%08x mode=%u "
              "result=%08x expected=%08x flags=%u/%u\n",
              i, vector->a, vector->b, vector->c, vector->mode, result,
              vector->result, flags, vector->flags);
      return 1;
    }
  }

  for (unsigned i = 0; i < fma64_vector_count; ++i) {
    const typeof(fma64_vectors[0]) *vector = &fma64_vectors[i];
    unsigned flags = 0;
    uint64_t result = __m68k_strict_fmadf_bits(
        high_word(vector->a), low_word(vector->a), high_word(vector->b),
        low_word(vector->b), high_word(vector->c), low_word(vector->c),
        vector->mode, &flags);
    if (result != vector->result || flags != vector->flags) {
      fprintf(stderr,
              "vector=%u a=%08x%08x b=%08x%08x c=%08x%08x mode=%u "
              "result=%08x%08x expected=%08x%08x flags=%u/%u\n",
              i, high_word(vector->a), low_word(vector->a), high_word(vector->b),
              low_word(vector->b), high_word(vector->c), low_word(vector->c),
              vector->mode, high_word(result), low_word(result),
              high_word(vector->result), low_word(vector->result), flags,
              vector->flags);
      return 1;
    }
  }
  return 0;
}
