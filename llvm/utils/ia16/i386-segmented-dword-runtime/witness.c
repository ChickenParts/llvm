// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

typedef uint32_t __attribute__((address_space(2))) *ss_u32;

extern void cp_ss(ss_u32, ss_u32);
extern uint32_t caller(uint32_t, uint32_t, uint32_t, int);
extern uint32_t wrap_load(ss_u32);
extern void wrap_store(ss_u32, uint32_t);
extern uint32_t count(uint32_t);
extern uint32_t count_nested(uint32_t);
extern volatile uint32_t sink;

unsigned witness(void) {
  uint32_t src[2] = {0x89abcdefUL, 0xfedcba98UL};
  uint32_t dst[3] = {0, 0, 0x12345678UL};

  cp_ss((ss_u32)&dst[0], (ss_u32)&src[0]);
  if (dst[0] != 0x89abcdefUL || dst[1] != 0x11111110UL ||
      dst[2] != 0x12345678UL)
    return 1;

  // Also force actual word (but not dword) alignment, independently of the
  // compiler's placement of the local arrays.
  ss_u32 word_src = (ss_u32)0x1002U;
  ss_u32 word_dst = (ss_u32)0x1022U;
  word_src[0] = 0x76543210UL;
  word_src[1] = 0xffffffffUL;
  word_dst[0] = 0;
  word_dst[1] = 0;
  word_dst[2] = 2;
  cp_ss(word_dst, word_src);
  if (word_dst[0] != 0x76543210UL || word_dst[1] != 1 || word_dst[2] != 2)
    return 4;

  // The public ABI crosses from the 8086 caller into the scoped i386
  // function; its private callee can use native 386 registers internally.
  if (caller(0x10003UL, 7, 0x12340000UL, 1) != 0x123b0015UL ||
      caller(0x10003UL, 7, 0x12340000UL, 0) != 0x123b0016UL)
    return 5;

  if (count(0x2000UL) != 8)
    return 6;
  if (count_nested(0x2000UL) != 8 || sink != 0x3c00UL)
    return 7;

  // The unannotated IR operations deliberately access a raw offset that
  // wraps within SS. No ordinary C object is dereferenced at that offset.
  ss_u32 wrap = (ss_u32)0xfffeU;
  if (wrap_load(wrap) != 0x12345678UL)
    return 2;
  wrap_store(wrap, 0xa1b2c3d4UL);
  if (wrap_load(wrap) != 0xa1b2c3d4UL)
    return 3;
  return 0;
}
