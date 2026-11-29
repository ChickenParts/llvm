// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_ir32(uint32_t, uint32_t, int, uint32_t *);
extern void capture_c32(uint32_t, uint32_t, int, uint32_t *);
extern void capture_ir64(uint64_t, uint64_t, int, uint32_t *);
extern void capture_c64(uint64_t, uint64_t, int, uint32_t *);
static int check(const uint32_t *got, const uint32_t *want, unsigned fpsr,
                 unsigned fpcr, unsigned expected) {
  if ((got[0] & 0xffff0000U) != (want[0] & 0xffff0000U) || got[1] != want[1] ||
      got[2] != want[2] || fpsr != expected || fpcr != 0xb0) {
    printf(
        "FAIL got %08x %08x %08x expected %08x %08x %08x fpsr %08x fpcr %08x\n",
        got[0], got[1], got[2], want[0], want[1], want[2], fpsr, fpcr);
    return 1;
  }
  return 0;
}
int main(void) {
  static const uint32_t bits32[] = {0x7f800001, 0xff800123, 0x7fc01234,
                                    0,          0x80000000, 1,
                                    0x3f800000, 0x7f800000};
  static const uint64_t bits64[] = {
      UINT64_C(0x7ff0000000000001), UINT64_C(0xfff0000000001234),
      UINT64_C(0x7ff8000000005678), 0,
      UINT64_C(0x8000000000000000), 1,
      UINT64_C(0x3ff0000000000000), UINT64_C(0x7ff0000000000000)};
  static const uint32_t ext32[8][3] = {
      {0x7fff0000, 0x80000100, 0}, {0xffff0000, 0x80012300, 0},
      {0x7fff0000, 0xc0123400, 0}, {0, 0, 0},
      {0x80000000, 0, 0},          {0x3f6a0000, 0x80000000, 0},
      {0x3fff0000, 0x80000000, 0}, {0x7fff0000, 0x80000000, 0}};
  static const uint32_t ext64[8][3] = {{0x7fff0000, 0x80000000, 0x800},
                                       {0xffff0000, 0x80000000, 0x91a000},
                                       {0x7fff0000, 0xc0000000, 0x2b3c000},
                                       {0, 0, 0},
                                       {0x80000000, 0, 0},
                                       {0x3bcd0000, 0x80000000, 0},
                                       {0x3fff0000, 0x80000000, 0},
                                       {0x7fff0000, 0x80000000, 0}};
  static const uint32_t two[3] = {0x40000000, 0x80000000, 0};
  static const uint32_t one[3] = {0x3fff0000, 0x80000000, 0};
  for (unsigned i = 0; i < 8; i++)
    for (unsigned c = 0; c < 2; c++)
      for (unsigned kind = 0; kind < 2; kind++) {
        uint32_t out[3] = {0}, fpsr, fpcr;
        const uint32_t *want = c ? two : ext32[i];
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(0xb0U), "d"(0x005a5510U)
                         : "memory");
        (kind ? capture_c32 : capture_ir32)(bits32[i], 0x3fc00000, c, out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(fpcr)
                         :
                         : "memory");
        if (check(out, want, fpsr, fpcr, kind && !c ? 0x005a5510 : 0x005a0010))
          return 1;
        want = c ? one : ext64[i];
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(0xb0U), "d"(0x005a5510U)
                         : "memory");
        (kind ? capture_c64
              : capture_ir64)(bits64[i], UINT64_C(0x3ff8000000000000), c, out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(fpcr)
                         :
                         : "memory");
        if (check(out, want, fpsr, fpcr, kind && !c ? 0x005a5510 : 0x005a0010))
          return 2;
      }
  puts("PASS mixed raw/quiet select and phi FP0 bits and status");
  return 0;
}
