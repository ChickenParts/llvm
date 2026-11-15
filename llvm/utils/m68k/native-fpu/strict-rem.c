#include <stdint.h>
#include <stdio.h>
#include "strict-rem-vectors.h"

typedef void (*operation)(const void *, const void *, void *, unsigned *,
                          unsigned *, unsigned *);
#define DECLARE(FP, MODE) \
  extern void raw_rem_##FP##_##MODE(const void *, const void *, void *, \
                                   unsigned *, unsigned *, unsigned *)
#define MODES(FP) \
  DECLARE(FP, dynamic); DECLARE(FP, nearest); DECLARE(FP, zero); \
  DECLARE(FP, up); DECLARE(FP, down); DECLARE(FP, away)
MODES(f32);
MODES(f64);
#define ROW(FP) {raw_rem_##FP##_dynamic, raw_rem_##FP##_nearest, \
                 raw_rem_##FP##_zero, raw_rem_##FP##_up, \
                 raw_rem_##FP##_down, raw_rem_##FP##_away}
static const operation operations[2][6] = {ROW(f32), ROW(f64)};
extern void unused_rem_f32(const void *, const void *);
extern void unused_rem_f64(const void *, const void *);
extern void call_rem_f32(const void *, const void *);
extern void call_rem_f64(const void *, const void *);
extern void return_rem_f32(const void *, const void *, void *, unsigned *,
                           unsigned *);
extern void return_rem_f64(const void *, const void *, void *, unsigned *,
                           unsigned *);
extern void graph_rem_f32(unsigned, const void *, const void *, void *);
extern void graph_rem_f64(unsigned, const void *, const void *, void *);
volatile uint64_t rem_argument_bits;
volatile unsigned rem_argument_status;
volatile unsigned rem_argument_calls;

static const unsigned seeds[] = {0x005a0000U, 0x015a55a0U};
static void environment(unsigned control, unsigned seed) {
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   : : "d"(control), "d"(seed) : "memory");
}
static unsigned status(void) {
  unsigned result;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(result) : : "memory");
  return result;
}
static unsigned control(void) {
  unsigned result;
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(result) : : "memory");
  return result;
}
static unsigned expected_status(uint64_t bits, unsigned width, unsigned flags,
                                 unsigned seed) {
  unsigned fb = width == 32 ? 23U : 52U;
  unsigned eb = width == 32 ? 8U : 11U;
  uint64_t sign = UINT64_C(1) << (width - 1);
  uint64_t fraction = (UINT64_C(1) << fb) - 1;
  uint64_t exponent = ((UINT64_C(1) << eb) - 1) << fb;
  unsigned cc = bits & sign ? 0x08000000U : 0;
  if ((bits & exponent) == exponent)
    cc |= bits & fraction ? 0x01000000U : 0x02000000U;
  else if (!(bits & ~sign))
    cc |= 0x04000000U;
  return (seed & 0xf0ff00ffU) | cc |
         (flags == 2 ? 0x4080U : flags == 1 ? 0x2080U : 0);
}
static int fail(unsigned index, const char *what, uint64_t actual,
                 uint64_t expected) {
  fprintf(stderr, "remainder %u %s: %016llx expected %016llx\n", index, what,
          (unsigned long long)actual, (unsigned long long)expected);
  return 1;
}

int main(void) {
  unsigned count = sizeof(rem_vectors) / sizeof(rem_vectors[0]);
  for (unsigned precision = 0; precision < 3; ++precision)
    for (unsigned rounding = 0; rounding < 4; ++rounding)
      for (unsigned mode = 0; mode < 6; ++mode)
        for (unsigned seed_index = 0; seed_index < 2; ++seed_index)
          for (unsigned i = 0; i < count; ++i) {
            /* All vectors once; a bounded sample under every other mode. */
            if ((precision || rounding || mode || seed_index) && i % 97)
              continue;
            unsigned fp64 = rem_vectors[i].width == 64;
            unsigned fpcr = (precision << 6) | (rounding << 4);
            unsigned seed = seeds[seed_index];
            uint32_t a32 = (uint32_t)rem_vectors[i].a;
            uint32_t b32 = (uint32_t)rem_vectors[i].b, out32 = 0;
            uint64_t a64 = rem_vectors[i].a, b64 = rem_vectors[i].b, out64 = 0;
            const void *a = fp64 ? (const void *)&a64 : (const void *)&a32;
            const void *b = fp64 ? (const void *)&b64 : (const void *)&b32;
            void *out = fp64 ? (void *)&out64 : (void *)&out32;
            unsigned before = ~0U, after = ~0U, fpcr_after = ~0U;
            environment(fpcr, seed);
            operations[fp64][mode](a, b, out, &before, &after, &fpcr_after);
            uint64_t actual = fp64 ? out64 : out32;
            unsigned expected = expected_status(rem_vectors[i].result,
                rem_vectors[i].width, rem_vectors[i].flags, seed);
            if (actual != rem_vectors[i].result)
              return fail(i, "bits", actual, rem_vectors[i].result);
            if (before != seed || after != expected || fpcr_after != fpcr)
              return fail(i, before != seed ? "before FPSR" :
                          after != expected ? "after FPSR" : "FPCR",
                          before != seed ? before :
                          after != expected ? after : fpcr_after,
                          before != seed ? seed :
                          after != expected ? expected : fpcr);
          }

  for (unsigned i = 0; i < count; ++i) {
    if (!rem_vectors[i].flags && i % 113)
      continue;
    unsigned fp64 = rem_vectors[i].width == 64;
    unsigned fpcr = 0xa0U, seed = seeds[1];
    uint32_t a32 = (uint32_t)rem_vectors[i].a;
    uint32_t b32 = (uint32_t)rem_vectors[i].b, out32 = 0;
    uint64_t a64 = rem_vectors[i].a, b64 = rem_vectors[i].b, out64 = 0;
    const void *a = fp64 ? (const void *)&a64 : (const void *)&a32;
    const void *b = fp64 ? (const void *)&b64 : (const void *)&b32;
    void *out = fp64 ? (void *)&out64 : (void *)&out32;
    unsigned expected = expected_status(rem_vectors[i].result,
        rem_vectors[i].width, rem_vectors[i].flags, seed);
    environment(fpcr, seed);
    if (fp64) unused_rem_f64(a, b); else unused_rem_f32(a, b);
    if (status() != expected || control() != fpcr)
      return fail(i, "unused FPSR", status(), expected);
    rem_argument_calls = 0;
    environment(fpcr, seed);
    if (fp64) call_rem_f64(a, b); else call_rem_f32(a, b);
    if (rem_argument_bits != rem_vectors[i].result ||
        rem_argument_status != expected || rem_argument_calls != 1)
      return fail(i, "call boundary", rem_argument_bits, rem_vectors[i].result);
    unsigned returned = ~0U, consumed = ~0U;
    environment(fpcr, seed);
    if (fp64) return_rem_f64(a, b, out, &returned, &consumed);
    else return_rem_f32(a, b, out, &returned, &consumed);
    if ((fp64 ? out64 : out32) != rem_vectors[i].result)
      return fail(i, "return bits", fp64 ? out64 : out32, rem_vectors[i].result);
    if (returned != expected)
      return fail(i, "return boundary", returned, expected);
    unsigned consumed_expected = expected_status(rem_vectors[i].result,
        rem_vectors[i].width, 0, expected);
    if (consumed != consumed_expected || control() != fpcr)
      return fail(i, "return consumer FPSR", consumed, consumed_expected);
    /* Distinct PHI edges and select arms reverse the operand order. */
    for (unsigned choose = 0; choose < 2; ++choose) {
      environment(fpcr, seed);
      if (fp64) graph_rem_f64(choose, a, b, out);
      else graph_rem_f32(choose, a, b, out);
      uint64_t graph_bits = choose ? rem_vectors[i].result : rem_vectors[i].reverse;
      unsigned graph_flags = choose ? rem_vectors[i].flags : rem_vectors[i].reverse_flags;
      unsigned graph_status = expected_status(graph_bits, rem_vectors[i].width,
                                               graph_flags, seed);
      if ((fp64 ? out64 : out32) != graph_bits)
        return fail(i, "select/PHI bits", fp64 ? out64 : out32, graph_bits);
      if (status() != graph_status)
        return fail(i, "select/PHI", status(), graph_status);
    }
  }
  environment(0, 0);
  return 0;
}
