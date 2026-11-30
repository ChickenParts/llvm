// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "strict-int-round-vectors.h"
#include <stdio.h>
extern uint32_t __m68k_strict_iroundsfsi_raw(uint32_t, uint32_t, uint32_t,
                                             uint32_t);
extern uint64_t __m68k_strict_iroundsfdi_raw(uint32_t, uint32_t, uint32_t,
                                             uint32_t);
extern uint32_t __m68k_strict_irounddfsi_raw(uint32_t, uint32_t, uint32_t,
                                             uint32_t, uint32_t);
extern uint64_t __m68k_strict_irounddfdi_raw(uint32_t, uint32_t, uint32_t,
                                             uint32_t, uint32_t);
extern uint32_t lrint32(uint32_t);
extern uint64_t llrint64(uint64_t);
extern uint32_t lround32(uint64_t);
extern uint64_t llround64(uint32_t);

static int check(unsigned i, unsigned mode, unsigned fpcr_mode, unsigned away) {
  const uint64_t bits = vectors[i].bits;
  unsigned iw = vectors[i].iw, ow = vectors[i].ow, flags = vectors[i].flags;
  unsigned seed = 0x055a5510U | ((i & 1) ? 0x88U : 0U);
  unsigned control = 0x80U | (fpcr_mode << 4), fpsr, fpcr;
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   :
                   : "d"(control), "d"(seed)
                   : "memory");
  uint64_t result;
  if (iw == 32 && ow == 32)
    result = __m68k_strict_iroundsfsi_raw((uint32_t)bits, ow, away, mode);
  else if (iw == 32)
    result = __m68k_strict_iroundsfdi_raw((uint32_t)bits, ow, away, mode);
  else if (ow == 32)
    result = __m68k_strict_irounddfsi_raw(bits >> 32, bits, ow, away, mode);
  else
    result = __m68k_strict_irounddfdi_raw(bits >> 32, bits, ow, away, mode);
  __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                   : "=d"(fpsr), "=d"(fpcr)
                   :
                   : "memory");
  unsigned current = flags == 1   ? 0x200U
                     : flags == 2 ? 0x2000U
                     : flags == 4 ? 0x4000U
                                  : 0;
  unsigned expected = (seed & 0xffff00ffU) | current |
                      (flags == 1                   ? 8U
                       : (flags == 2 || flags == 4) ? 0x80U
                                                    : 0);
  uint64_t wanted = ow == 32 ? (uint32_t)vectors[i].result : vectors[i].result;
  if ((flags != 2 && flags != 4 && result != wanted) || fpsr != expected ||
      fpcr != control) {
    fprintf(stderr,
            "int round vector %u mode %u: result %llx fpsr %x fpcr %x expected "
            "%x\n",
            i, mode, (unsigned long long)result, fpsr, fpcr, expected);
    return 1;
  }
  return 0;
}
int main(void) {
  static const unsigned fpcr_modes[] = {1, 0, 3, 2};
  for (unsigned i = 0; i < vector_count; ++i) {
    if (check(i, vectors[i].mode, i & 3, 0))
      return 1;
    if (vectors[i].mode == fpcr_modes[i & 3] && check(i, 5, i & 3, 0))
      return 2;
    if (vectors[i].mode == 4 && check(i, 0, i & 3, 1))
      return 3;
  }
  unsigned fpsr;
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   :
                   : "d"(0x80U), "d"(0U)
                   : "memory");
  if (lrint32(0x3fc00000U) != 2)
    return 4;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if ((fpsr & 0xffff) != 0x208)
    return 5;
  if (llrint64(UINT64_C(0x3ff8000000000000)) != 2)
    return 6;
  if (lround32(UINT64_C(0xbff8000000000000)) != (uint32_t)-2)
    return 7;
  if (llround64(0xbfc00000U) != (uint64_t)-2)
    return 8;
  puts("PASS strict integer rounding guest vectors and compiler ABI");
  return 0;
}
