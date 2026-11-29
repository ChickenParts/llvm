// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-round-vectors.h"
#include <stdio.h>
extern uint32_t ceil32_bits(uint32_t);
extern uint64_t rint64_bits(uint64_t);
extern uint32_t __m68k_strict_roundsf_raw(uint32_t, uint32_t, uint32_t);
extern uint64_t __m68k_strict_rounddf_raw(uint32_t, uint32_t, uint32_t,
                                          uint32_t);

static unsigned condition(uint64_t bits, unsigned width) {
  unsigned fraction_bits = width == 32 ? 23 : 52;
  unsigned exponent_bits = width == 32 ? 8 : 11;
  uint64_t sign = UINT64_C(1) << (width - 1);
  uint64_t exp = ((UINT64_C(1) << exponent_bits) - 1) << fraction_bits;
  uint64_t fraction = (UINT64_C(1) << fraction_bits) - 1;
  unsigned cc = bits & sign ? 0x08000000 : 0;
  if (!(bits & ~sign))
    cc |= 0x04000000;
  else if ((bits & exp) == exp)
    cc |= (bits & fraction) ? 0x01000000 : 0x02000000;
  return cc;
}

static int check(unsigned i, unsigned mode, unsigned fpcr_mode) {
  uint64_t input = round_vectors[i].input;
  unsigned width = round_vectors[i].width,
           operation = round_vectors[i].operation;
  unsigned flags = round_vectors[i].flags;
  unsigned initial_fpcr = 0x80 | (fpcr_mode << 4),
           initial_fpsr = 0x005a5510 | (i & 1 ? 0x08 : 0);
  unsigned fpsr, fpcr;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(initial_fpcr) : "memory");
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(initial_fpsr) : "memory");
  uint64_t result =
      width == 32 ? __m68k_strict_roundsf_raw((uint32_t)input, operation, mode)
                  : __m68k_strict_rounddf_raw((uint32_t)(input >> 32),
                                              (uint32_t)input, operation, mode);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  unsigned current = flags == 2 ? 0x4000 : flags == 1 ? 0x0200 : 0;
  unsigned accrued = flags == 2 ? 0x80 : flags == 1 ? 0x08 : 0;
  if (result != round_vectors[i].result || fpcr != initial_fpcr ||
      (fpsr & 0x0f000000) != condition(result, width) ||
      (fpsr & 0x00ff0000) != (initial_fpsr & 0x00ff0000) ||
      (fpsr & 0xff00) != current ||
      (fpsr & 0xff) != ((initial_fpsr & 0xff) | accrued)) {
    fprintf(stderr, "round guest vector %u mode %u fpcr %x fpsr %x flags %u\n",
            i, mode, fpcr, fpsr, flags);
    return 1;
  }
  return 0;
}
int main(void) {
  static const unsigned fpcr_modes[] = {1, 0, 3, 2};
  for (unsigned i = 0; i < round_vector_count; ++i) {
    unsigned fpcr_mode = i & 3;
    if (check(i, round_vectors[i].mode, fpcr_mode))
      return 1;
    if (round_vectors[i].operation >= 3)
      for (unsigned dynamic_mode = 0; dynamic_mode < 4; ++dynamic_mode)
        if (round_vectors[i].mode == fpcr_modes[dynamic_mode] &&
            check(i, 5, dynamic_mode))
          return 2;
  }
  unsigned fpsr, fpcr;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(0xb0U) : "memory");
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x10U) : "memory");
  uint32_t ceil_bits = ceil32_bits(0xbf000000U); // ceil(-0.5) is -0.
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if (ceil_bits != 0x80000000U || (fpsr & 0xffff) != 0x10)
    return 3;
  uint64_t rint_bits = rint64_bits(UINT64_C(0x3ff8000000000000));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  if (rint_bits != UINT64_C(0x4000000000000000) || (fpsr & 0xffff) != 0x0218 ||
      fpcr != 0xb0)
    return 4;
  printf("PASS %u strict round guest vectors and compiler ABI\n",
         round_vector_count);
  return 0;
}
