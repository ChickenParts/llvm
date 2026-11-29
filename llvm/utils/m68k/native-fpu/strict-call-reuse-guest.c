// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern void capture_ir32(uint32_t, uint32_t *),
    capture_c32(uint32_t, uint32_t *);
extern void capture_original32(uint32_t, uint32_t *);
extern void capture_ir64(uint64_t, uint32_t *),
    capture_c64(uint64_t, uint32_t *);
extern void capture_multi_ir32(uint32_t, uint32_t *),
    capture_multi_c32(uint32_t, uint32_t *);
extern volatile unsigned source_calls, observe_calls;
static int check(const uint32_t *v, uint32_t a, uint32_t b, uint32_t c) {
  return (v[0] & 0xffff0000U) != a || v[1] != b || v[2] != c;
}
int main(void) {
  static const uint32_t in32[] = {0x3f800000, 0x7fc00123, 0x7f800001};
  static const uint64_t in64[] = {UINT64_C(0x3ff0000000000000),
                                  UINT64_C(0x7ff8000000000123),
                                  UINT64_C(0x7ff0000000000001)};
  static const uint32_t ext32[][3] = {{0x40000000, 0x80000000, 0},
                                      {0x7fff0000, 0xc0012300, 0},
                                      {0x7fff0000, 0xc0000100, 0}};
  static const uint32_t ext64[][3] = {{0x40000000, 0x80000000, 0},
                                      {0x7fff0000, 0xc0000000, 0x91800},
                                      {0x7fff0000, 0xc0000000, 0x800}};
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x80 | mode << 4;
    for (unsigned i = 0; i < 3; ++i) {
      for (unsigned k = 0; k < 3; ++k) {
        void (*f)(uint32_t, uint32_t *) = k == 0   ? capture_ir32
                                          : k == 1 ? capture_c32
                                                   : capture_original32;
        uint32_t out[3], fpsr, after;
        source_calls = observe_calls = 0;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        f(in32[i], out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext32[i][0], ext32[i][1], ext32[i][2]) ||
            (fpsr & 0xffff) != (i == 2 ? 0x4090 : 0x10) || after != fpcr ||
            source_calls != 1 || observe_calls != (k == 2 ? 0U : 1U)) {
          printf("FAIL f32 mode=%u input=%u lane=%u %08x %08x %08x fpsr=%x "
                 "calls=%u/%u\n",
                 mode, i, k, out[0], out[1], out[2], fpsr, source_calls,
                 observe_calls);
          return 1;
        }
      }
      for (unsigned k = 0; k < 2; ++k) {
        void (*f)(uint32_t, uint32_t *) =
            k ? capture_multi_c32 : capture_multi_ir32;
        uint32_t out[3], fpsr;
        source_calls = observe_calls = 0;
        __asm__ volatile("fmove.l %0, %%fpcr\\n\\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        f(in32[i], out);
        __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
        uint32_t high = i == 0 ? 0xc0000000U : ext32[i][1];
        uint32_t exp = i == 0 ? 0x40000000U : ext32[i][0];
        if (check(out, exp, high, ext32[i][2]) ||
            (fpsr & 0xffff) != (i == 2 ? 0x4090 : 0x10) || source_calls != 1 ||
            observe_calls != 2)
          return 3;
      }
      for (unsigned k = 0; k < 2; ++k) {
        void (*f)(uint64_t, uint32_t *) = k ? capture_c64 : capture_ir64;
        uint32_t out[3], fpsr, after;
        source_calls = observe_calls = 0;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                         :
                         : "d"(fpcr), "d"(0x005a0010U)
                         : "memory");
        f(in64[i], out);
        __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                         : "=d"(fpsr), "=d"(after)
                         :
                         : "memory");
        if (check(out, ext64[i][0], ext64[i][1], ext64[i][2]) ||
            (fpsr & 0xffff) != (i == 2 ? 0x4090 : 0x10) || after != fpcr ||
            source_calls != 1 || observe_calls != 1) {
          printf("FAIL f64 mode=%u input=%u lane=%u %08x %08x %08x fpsr=%x "
                 "calls=%u/%u\n",
                 mode, i, k, out[0], out[1], out[2], fpsr, source_calls,
                 observe_calls);
          return 2;
        }
      }
    }
  }
  puts("PASS strict call result reuse, NaN payloads, counts and status");
  return 0;
}
