// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_c32(uint32_t, int, uint32_t *);
extern void capture_ir32(uint32_t, int, uint32_t *);
extern void capture_c64(uint64_t, int, uint32_t *);
extern void capture_ir64(uint64_t, int, uint32_t *);
extern int c_loop_env(float, int);
static int check(const uint32_t *v, uint32_t a, uint32_t b, uint32_t c) {
  return (v[0] & 0xffff0000U) != a || v[1] != b || v[2] != c;
}
int main(void) {
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x80 | mode << 4, fpsr, after;
    for (unsigned k = 0; k < 2; ++k) {
      void (*f32)(uint32_t, int, uint32_t *) = k ? capture_ir32 : capture_c32;
      void (*f64)(uint64_t, int, uint32_t *) = k ? capture_ir64 : capture_c64;
      uint32_t out[3];
      __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                       :
                       : "d"(fpcr), "d"(0x005a0010U)
                       : "memory");
      f32(0x3f800000U, 4, out);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                       : "=d"(fpsr), "=d"(after)
                       :
                       : "memory");
      if (check(out, 0x40000000, 0x80000000, 0) || (fpsr & 0xffff) != 0x10 ||
          after != fpcr)
        return 1;
      f64(UINT64_C(0x4000000000000000), 4, out);
      if (check(out, 0x3fff0000, 0x80000000, 0))
        return 2;
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
      f32(0x7f800001U, 0, out);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
      if (check(out, 0x7fff0000, 0x80000100, 0) || fpsr != 0x005a0010)
        return 3;
      f64(UINT64_C(0x7ff0000000000001), 0, out);
      if (check(out, 0x7fff0000, 0x80000000, 0x800))
        return 4;
      f32(0x7f800001U, 1, out);
      __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
      if (check(out, 0x7fff0000, 0xc0000100, 0) || (fpsr & 0xffff) != 0x4090)
        return 5;
      __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
      f32(0x4b800000U, 1, out);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                       : "=d"(fpsr), "=d"(after)
                       :
                       : "memory");
      if (check(out, 0x40170000, mode == 3 ? 0x80000100 : 0x80000000, 0) ||
          (fpsr & 0xffff) != 0x0218 || after != fpcr)
        return 6;
    }
  }
  if (c_loop_env(1.0f, 4) != 0 || c_loop_env(16777216.0f, 1) != 1)
    return 7;
  puts("PASS strict local loops C/IR, FP0 payload and FPCR/FPSR");
  return 0;
}
