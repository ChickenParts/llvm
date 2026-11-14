#include <stdint.h>
#include "call-result-vectors.h"
extern uint32_t __m68k_fp80_to_sf_bits(uint32_t, uint32_t, uint32_t, uint32_t);
extern uint64_t __m68k_fp80_to_df_bits(uint32_t, uint32_t, uint32_t, uint32_t);
extern int printf(const char *, ...);

int main(void) {
  for (unsigned i = 0;
       i != sizeof(call_result_vectors) / sizeof(call_result_vectors[0]); ++i) {
    const struct call_result_vector *v = &call_result_vectors[i];
    uint64_t result = v->width == 32
        ? __m68k_fp80_to_sf_bits(v->se, v->high, v->low, v->fpcr)
        : __m68k_fp80_to_df_bits(v->se, v->high, v->low, v->fpcr);
    if ((uint32_t)(result >> 32) != v->result_high ||
        (uint32_t)result != v->result_low) {
      printf("call-result vector %u: got %x:%x expected %x:%x\n", i,
             (unsigned)(result >> 32), (unsigned)result,
             v->result_high, v->result_low);
      return 1;
    }
  }
  return 0;
}
