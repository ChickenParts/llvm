#include <stdint.h>
#include "strict-int-double-vectors.h"

#ifdef TEST_HELPERS
extern uint64_t __m68k_strict_floatsidf_raw(uint32_t);
extern uint64_t __m68k_strict_floatunsidf_raw(uint32_t);
static unsigned clears, classifications;
static uint64_t classified;
void __m68k_strict_clear_current(void) { ++clears; }
void __m68k_strict_ccdf(uint64_t bits) { ++classifications; classified = bits; }
int main(void) {
  for (unsigned i = 0; i < sizeof(int_double_vectors) / sizeof(int_double_vectors[0]); ++i) {
    uint64_t s = __m68k_strict_floatsidf_raw(int_double_vectors[i].input);
    if (s != int_double_vectors[i].signed_bits || classified != s) return 1;
    uint64_t u = __m68k_strict_floatunsidf_raw(int_double_vectors[i].input);
    if (u != int_double_vectors[i].unsigned_bits || classified != u) return 2;
    if (clears != 2 * (i + 1) || classifications != clears) return 3;
  }
  return 0;
}
#else
typedef void (*operation)(unsigned, uint64_t *, unsigned *, unsigned *, unsigned *);
#define DECLARE(N) extern void raw_signed_##N(unsigned, uint64_t *, unsigned *, unsigned *, unsigned *); \
                  extern void raw_unsigned_##N(unsigned, uint64_t *, unsigned *, unsigned *, unsigned *);
DECLARE(dynamic) DECLARE(nearest) DECLARE(zero) DECLARE(down) DECLARE(up) DECLARE(away)
static operation signed_ops[] = {raw_signed_dynamic, raw_signed_nearest, raw_signed_zero, raw_signed_down, raw_signed_up, raw_signed_away};
static operation unsigned_ops[] = {raw_unsigned_dynamic, raw_unsigned_nearest, raw_unsigned_zero, raw_unsigned_down, raw_unsigned_up, raw_unsigned_away};
extern uint64_t raw_double_phi(unsigned, unsigned);
extern uint64_t raw_double_select(unsigned, unsigned);
extern void raw_double_loop(unsigned *, uint64_t *);
extern void raw_double_loop_phi(unsigned *, uint64_t *);
extern void raw_double_call(unsigned);
extern void raw_double_unused(unsigned);
extern double raw_double_return(unsigned);
extern void observe_double_return(unsigned, uint32_t *, unsigned *);
volatile unsigned int_double_calls;
volatile uint64_t int_double_call_bits;
volatile unsigned int_double_call_status;
static void environment(unsigned control, unsigned status) {
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" : : "d"(control), "d"(status) : "memory");
}
static unsigned expected_status(uint64_t bits, unsigned seed) {
  unsigned cc = !bits ? 0x04000000U : (bits >> 63) ? 0x08000000U : 0;
  return (seed & 0xf0ff00ffU) | cc;
}
int main(void) {
  const unsigned seed = 0x015a55a0U;
  for (unsigned precision = 0; precision < 3; ++precision)
    for (unsigned mode = 0; mode < 4; ++mode)
      for (unsigned op = 0; op < 6; ++op)
        for (unsigned i = 0; i < sizeof(int_double_vectors) / sizeof(int_double_vectors[0]); ++i)
          for (unsigned sign = 0; sign < 2; ++sign) {
            unsigned control = (precision << 6) | (mode << 4), status, converted, after, actual_control;
            uint64_t bits, expected = sign ? int_double_vectors[i].signed_bits : int_double_vectors[i].unsigned_bits;
            environment(control, seed);
            (sign ? signed_ops[op] : unsigned_ops[op])(int_double_vectors[i].input, &bits, &status, &converted, &after);
            __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(actual_control) : : "memory");
            if (bits != expected || converted != int_double_vectors[i].input) return 1;
            if (status != expected_status(expected, seed) || (after & 0xffffU) != (seed & 0xffU)) return 2;
            if (actual_control != control) return 3;
          }
  for (unsigned i = 0; i < sizeof(int_double_vectors) / sizeof(int_double_vectors[0]); ++i) {
    unsigned value = int_double_vectors[i].input;
    for (unsigned choose = 0; choose < 2; ++choose) {
      uint64_t expected = choose ? int_double_vectors[i].unsigned_bits : int_double_vectors[i].signed_bits;
      environment(0x70, seed);
      if (raw_double_phi(choose, value) != expected) return 4;
      environment(0x70, seed);
      if (raw_double_select(choose, value) != expected) return 5;
    }
    int_double_calls = 0;
    environment(0x70, seed);
    raw_double_call(value);
    if (int_double_calls != 1 || int_double_call_bits != int_double_vectors[i].unsigned_bits ||
        int_double_call_status != expected_status(int_double_vectors[i].unsigned_bits, seed)) return 6;
    unsigned image[3] = {0}, status;
    environment(0x70, seed);
    observe_double_return(value, image, &status);
    if (status != expected_status(int_double_vectors[i].unsigned_bits, seed)) return 7;
    // Exact positive integers have their extended exponent and significand
    // fully determined by the binary64 reference; use raw FMOVEM observation.
    uint64_t reference = int_double_vectors[i].unsigned_bits;
    unsigned exponent = (unsigned)(reference >> 52) & 0x7ff;
    uint64_t significand = value ? ((reference & UINT64_C(0xfffffffffffff)) | (UINT64_C(1) << 52)) << 11 : 0;
    if ((image[0] >> 16) != (value ? exponent + 16383 - 1023 : 0) ||
        image[1] != (uint32_t)(significand >> 32) || image[2] != (uint32_t)significand) return 8;
  }
  unsigned values[3] = {0, 0xffffffffU, 0x80000000U};
  uint64_t results[3];
  environment(0x70, seed);
  raw_double_loop(values, results);
  if (results[0] != 0 || results[1] != UINT64_C(0x41efffffffe00000) || results[2] != UINT64_C(0x41e0000000000000)) return 9;
  raw_double_loop_phi(values, results);
  if (results[0] != 0 || results[1] != 0 || results[2] != UINT64_C(0x41efffffffe00000)) return 11;
  environment(0x70, seed);
  raw_double_unused(1);
  unsigned status;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) : : "memory");
  if (status != expected_status(UINT64_C(0x3ff0000000000000), seed)) return 10;
  environment(0, 0);
  return 0;
}
#endif
