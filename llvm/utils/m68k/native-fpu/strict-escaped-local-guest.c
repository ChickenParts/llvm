// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_ir32(uint32_t, uint32_t *),
    capture_c32(uint32_t, uint32_t *);
extern void capture_ir64(uint64_t, uint32_t *),
    capture_c64(uint64_t, uint32_t *);
extern void capture_original32(uint32_t, int, uint32_t *);
extern volatile uint32_t replacement_high, replacement_low;
extern volatile uint32_t observed_high, observed_low, observed_int;
extern volatile uint32_t capture_count, mutate_count;
static int check(const uint32_t *v, uint32_t a, uint32_t b, uint32_t c) {
  return (v[0] & 0xffff0000U) != a || v[1] != b || v[2] != c;
}
int main(void) {
  static const uint32_t in32[] = {0x40800000, 0x7fc00123, 0x7f800001};
  static const uint64_t in64[] = {UINT64_C(0x4010000000000000),
                                  UINT64_C(0x7ff8000000000123),
                                  UINT64_C(0x7ff0000000000001)};
  static const uint32_t ext32[][3] = {{0x40010000, 0xc0000000, 0},
                                      {0x7fff0000, 0xc0012300, 0},
                                      {0x7fff0000, 0xc0000100, 0}};
  static const uint32_t ext64[][3] = {{0x40010000, 0xc0000000, 0},
                                      {0x7fff0000, 0xc0000000, 0x91800},
                                      {0x7fff0000, 0xc0000000, 0x800}};
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x80 | mode << 4;
    for (unsigned i = 0; i < 3; ++i) {
      for (unsigned k = 0; k < 3; ++k) {
        uint32_t out[3], fpsr, after;
        replacement_high = in32[i];
        replacement_low = observed_high = observed_low = observed_int = 0;
        capture_count = mutate_count = 0;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        if (k == 0)
          capture_ir32(0x3f800000U, out);
        else if (k == 1)
          capture_c32(0x3f800000U, out);
        else
          capture_original32(0x3f800000U, 2, out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext32[i][0], ext32[i][1], ext32[i][2]) ||
            (fpsr & 0xffff) != (i == 2 ? 0x4090 : 0x10) || after != fpcr ||
            capture_count != 1 || mutate_count != 1 ||
            observed_high != 0x40000000 || (k != 2 && observed_int != 2)) {
          printf("FAIL 32 mode=%u i=%u k=%u %08x %08x %08x fpsr=%x seen=%08x "
                 "n=%u calls=%u/%u\n",
                 mode, i, k, out[0], out[1], out[2], fpsr, observed_high,
                 observed_int, capture_count, mutate_count);
          return 1;
        }
      }
      for (unsigned k = 0; k < 2; ++k) {
        uint32_t out[3], fpsr, after;
        replacement_high = in64[i] >> 32;
        replacement_low = in64[i];
        observed_high = observed_low = capture_count = mutate_count = 0;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        if (k == 0)
          capture_ir64(UINT64_C(0x3ff0000000000000), out);
        else
          capture_c64(UINT64_C(0x3ff0000000000000), out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext64[i][0], ext64[i][1], ext64[i][2]) ||
            (fpsr & 0xffff) != (i == 2 ? 0x4090 : 0x10) || after != fpcr ||
            capture_count != 1 || mutate_count != 1 ||
            observed_high != 0x40000000 || observed_low != 0) {
          printf("FAIL 64 mode=%u i=%u k=%u %08x %08x %08x fpsr=%x "
                 "seen=%08x/%08x calls=%u/%u\n",
                 mode, i, k, out[0], out[1], out[2], fpsr, observed_high,
                 observed_low, capture_count, mutate_count);
          return 2;
        }
      }
    }
  }
  puts("PASS escaped locals, captured mutation, NaN payloads and FP status");
  return 0;
}
