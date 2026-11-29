// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include "strict-fpclass-generated.h"

// Independent one-hot oracle, including both NaN signs, signed zeros,
// subnormal boundaries, finite extrema, and infinities.
static const struct { uint32_t bits, cls; } inputs32[] = {
    {0x7f800001, 1}, {0xff800001, 1}, {0x7fc00000, 2}, {0xffc00000, 2},
    {0xff800000, 4}, {0xff7fffff, 8}, {0x80800000, 8},
    {0x807fffff, 16}, {0x80000001, 16}, {0x80000000, 32},
    {0, 64}, {1, 128}, {0x007fffff, 128}, {0x00800000, 256},
    {0x7f7fffff, 256}, {0x7f800000, 512}};
static const struct { uint64_t bits; uint32_t cls; } inputs64[] = {
    {0x7ff0000000000001ULL, 1}, {0xfff0000000000001ULL, 1},
    {0x7ff8000000000000ULL, 2}, {0xfff8000000000000ULL, 2},
    {0xfff0000000000000ULL, 4}, {0xffefffffffffffffULL, 8},
    {0x8010000000000000ULL, 8}, {0x800fffffffffffffULL, 16},
    {0x8000000000000001ULL, 16}, {0x8000000000000000ULL, 32},
    {0, 64}, {1, 128}, {0x000fffffffffffffULL, 128},
    {0x0010000000000000ULL, 256}, {0x7fefffffffffffffULL, 256},
    {0x7ff0000000000000ULL, 512}};

int main(void) {
  uint32_t zero = 0, fpsr;
  __asm__ volatile("fmove.l %0, %%fpcr" : : "d"(zero));
  for (unsigned mask = 0; mask < 1024; ++mask) {
    for (unsigned i = 0; i < sizeof(inputs32) / sizeof(inputs32[0]); ++i) {
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(zero));
      unsigned actual = tests32[mask](inputs32[i].bits, 0);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr));
      if (actual != !!(mask & inputs32[i].cls) || (fpsr & 0xff00))
        return 1;
    }
    for (unsigned i = 0; i < sizeof(inputs64) / sizeof(inputs64[0]); ++i) {
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(zero));
      unsigned actual = tests64[mask](inputs64[i].bits, 0);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr));
      if (actual != !!(mask & inputs64[i].cls) || (fpsr & 0xff00))
        return 2;
    }
    if (tests32[mask](0, 1) != !!(mask & 256) ||
        tests64[mask](0, 1) != !!(mask & 256))
      return 3;
  }
  return 0;
}
