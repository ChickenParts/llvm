// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_ir32(uint32_t, uint32_t *),
    capture_c32(uint32_t, uint32_t *);
extern void capture_ir64(uint64_t, uint32_t *),
    capture_c64(uint64_t, uint32_t *);
static int check(const uint32_t *v, uint32_t a, uint32_t b, uint32_t c) {
  return (v[0] & 0xffff0000U) != a || v[1] != b || v[2] != c;
}
int main(void) {
  static const uint32_t in32[] = {0x40000000, 0xc0000000, 0,
                                  0x80000000, 0x7fc00123, 0x7f800001};
  static const uint64_t in64[] = {UINT64_C(0x4000000000000000),
                                  UINT64_C(0xc000000000000000),
                                  0,
                                  UINT64_C(0x8000000000000000),
                                  UINT64_C(0x7ff8000000000123),
                                  UINT64_C(0x7ff0000000000001)};
  static const uint32_t ext32[][3] = {
      {0xbfff0000, 0x80000000, 0}, {0xbfff0000, 0x80000000, 0},
      {0x3fff0000, 0x80000000, 0}, {0x3fff0000, 0x80000000, 0},
      {0xffff0000, 0xc0012300, 0}, {0xffff0000, 0xc0000100, 0}};
  static const uint32_t ext64[][3] = {
      {0xbfff0000, 0x80000000, 0},       {0xbfff0000, 0x80000000, 0},
      {0x3fff0000, 0x80000000, 0},       {0x3fff0000, 0x80000000, 0},
      {0xffff0000, 0xc0000000, 0x91800}, {0xffff0000, 0xc0000000, 0x800}};
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x80 | mode << 4;
    for (unsigned i = 0; i < 6; ++i)
      for (unsigned k = 0; k < 2; ++k) {
        uint32_t out[3], fpsr, after;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        (k ? capture_c32 : capture_ir32)(in32[i], out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext32[i][0], ext32[i][1], ext32[i][2]) ||
            (fpsr & 0xffff) != (i == 5   ? 0x4090
                                : i == 4 ? 0x90
                                         : 0x10) ||
            after != fpcr) {
          printf("FAIL 32 m=%u i=%u k=%u result=%08x/%08x/%08x fpsr=%08x\n",
                 mode, i, k, out[0], out[1], out[2], fpsr);
          return 1;
        }
        __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
        (k ? capture_c64 : capture_ir64)(in64[i], out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext64[i][0], ext64[i][1], ext64[i][2]) ||
            (fpsr & 0xffff) != (i == 5   ? 0x4090
                                : i == 4 ? 0x90
                                         : 0x10) ||
            after != fpcr) {
          printf("FAIL 64 m=%u i=%u k=%u result=%08x/%08x/%08x fpsr=%08x\n",
                 mode, i, k, out[0], out[1], out[2], fpsr);
          return 2;
        }
      }
  }
  puts("PASS strict PHI/sign spill C/IR and status");
  return 0;
}
