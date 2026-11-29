#include "strict-fma64-vectors.h"
#include <stdio.h>

extern uint64_t __m68k_strict_fmadf_bits(uint32_t, uint32_t, uint32_t,
                                         uint32_t, uint32_t, uint32_t,
                                         unsigned, unsigned *);
extern uint64_t __m68k_strict_fmadf_raw(uint32_t, uint32_t, uint32_t,
                                        uint32_t, uint32_t, uint32_t,
                                        uint32_t);

static unsigned current_status(unsigned flags) {
  if (flags & 16)
    return 0x4000;
  if (flags & 8)
    return 0x2000;
  if (flags & 4)
    return 0x1200;
  if (flags & 2)
    return flags & 1 ? 0x0a00 : 0x0800;
  return flags & 1 ? 0x0200 : 0;
}

static unsigned accrued_status(unsigned flags) {
  if (flags & (16 | 8))
    return 0x80;
  if (flags & 4)
    return 0x48;
  if (flags & 2)
    return flags & 1 ? 0x28 : 0;
  return flags & 1 ? 0x08 : 0;
}

static unsigned high_word(uint64_t bits) { return (unsigned)(bits >> 32); }
static unsigned low_word(uint64_t bits) { return (unsigned)bits; }

static int check(uint64_t a, uint64_t b, uint64_t c, unsigned mode,
                 unsigned fpcr_mode, uint64_t expected, unsigned flags,
                 unsigned index) {
  unsigned initial_fpcr = 0x80 | (fpcr_mode << 4);
  unsigned initial_fpsr = 0x055a5510;
  unsigned fpcr, fpsr;
  static const unsigned fpcr_modes[] = {1, 0, 3, 2};
  unsigned kernel_mode = mode == 5 ? fpcr_modes[fpcr_mode] : mode;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(initial_fpcr) : "memory");
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(initial_fpsr) : "memory");

  unsigned kernel_flags;
  uint64_t kernel = __m68k_strict_fmadf_bits(
      high_word(a), low_word(a), high_word(b), low_word(b), high_word(c),
      low_word(c), kernel_mode, &kernel_flags);
  uint64_t raw = __m68k_strict_fmadf_raw(
      high_word(a), low_word(a), high_word(b), low_word(b), high_word(c),
      low_word(c), mode);
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");

  if (kernel != expected || raw != expected || kernel_flags != flags ||
      fpcr != initial_fpcr || (fpsr & 0xff00) != current_status(flags) ||
      (fpsr & 0xff) != (0x10 | accrued_status(flags))) {
    fprintf(stderr,
            "vector=%u a=%08x%08x b=%08x%08x c=%08x%08x mode=%u "
            "fpcr=%x result=%08x%08x/%08x%08x expected=%08x%08x "
            "flags=%u/%u fpsr=%08x\n",
            index, high_word(a), low_word(a), high_word(b), low_word(b),
            high_word(c), low_word(c), mode, fpcr, high_word(kernel),
            low_word(kernel), high_word(raw), low_word(raw),
            high_word(expected), low_word(expected), kernel_flags, flags, fpsr);
    return 1;
  }
  return 0;
}

int main(void) {
  for (unsigned i = 0; i < fma64_vector_count; ++i)
    if (check(fma64_vectors[i].a, fma64_vectors[i].b, fma64_vectors[i].c,
              fma64_vectors[i].mode, i & 3, fma64_vectors[i].result,
              fma64_vectors[i].flags, i))
      return 1;

  static const uint64_t tie_result[] = {
      UINT64_C(0x3ff0000000000000), UINT64_C(0x3ff0000000000000),
      UINT64_C(0x3ff0000000000000), UINT64_C(0x3ff0000000000001)};
  static const uint64_t negative_tie_result[] = {
      UINT64_C(0xbff0000000000000), UINT64_C(0xbff0000000000000),
      UINT64_C(0xbff0000000000001), UINT64_C(0xbff0000000000000)};
  for (unsigned mode = 0; mode != 4; ++mode) {
    if (check(UINT64_C(0x3ff0000000000000),
              UINT64_C(0x3ff0000000000000),
              UINT64_C(0x3ca0000000000000), 5, mode, tie_result[mode], 1,
              fma64_vector_count + mode))
      return 2;
    if (check(UINT64_C(0xbff0000000000000),
              UINT64_C(0x3ff0000000000000),
              UINT64_C(0xbca0000000000000), 5, mode,
              negative_tie_result[mode], 1, fma64_vector_count + 4 + mode))
      return 3;
    if (check(UINT64_C(0x3ff0000000000001),
              UINT64_C(0x3feffffffffffffe),
              UINT64_C(0xbff0000000000000), 5, mode,
              UINT64_C(0xb970000000000000), 0,
              fma64_vector_count + 8 + mode))
      return 4;
  }
  return 0;
}
