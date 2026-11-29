// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdio.h>
extern int local_aligned(uint32_t), local_byte_aligned(uint32_t);
extern int local_odd(uint32_t), local_atomic(uint32_t);
extern int local_double(uint64_t);
extern int local_integer_stores(uint32_t, uint32_t, int);
int main(void) {
  int (*const fns[])(uint32_t) = {local_aligned, local_byte_aligned, local_odd,
                                  local_atomic};
  for (unsigned i = 0; i < sizeof(fns) / sizeof(fns[0]); ++i) {
    uint32_t fpsr, fpcr;
    __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                     :
                     : "d"(0xb0U), "d"(0x005a0010U)
                     : "memory");
    int result = fns[i](0x3f800000U);
    __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                     : "=d"(fpsr), "=d"(fpcr)
                     :
                     : "memory");
    if (result != 1 || fpsr != 0x005a0010 || fpcr != 0xb0) {
      printf("finite local %u result %d fpsr %x fpcr %x\n", i, result, fpsr,
             fpcr);
      return 1;
    }
    __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
    (void)fns[i](0x7f800001U);
    __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1"
                     : "=d"(fpsr), "=d"(fpcr)
                     :
                     : "memory");
    if ((fpsr & 0xffff) != 0x4090 || fpcr != 0xb0) {
      printf("snan local %u fpsr %x fpcr %x\n", i, fpsr, fpcr);
      return 2;
    }
  }
  unsigned fpsr;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
  if (local_double(UINT64_C(0x3ff0000000000000)) != 1)
    return 3;
  (void)local_double(UINT64_C(0x7ff0000000000001));
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if ((fpsr & 0xffff) != 0x4090)
    return 4;
  if (local_integer_stores(0x3f800000U, 0x40000000U, 0) != 1 ||
      local_integer_stores(0x3f800000U, 0x40000000U, 1) != 2)
    return 5;
  __asm__ volatile("fmove.l %0, %%fpsr" : : "d"(0x005a0010U) : "memory");
  (void)local_integer_stores(0x3f800000U, 0x7f800001U, 1);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(fpsr) : : "memory");
  if ((fpsr & 0xffff) != 0x4090)
    return 6;
  puts(
      "PASS volatile aligned, align1, odd-address and atomic local conversion");
  return 0;
}
