// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

static ia16_regs32_t state;
static unsigned char e820_buffer[24] __attribute__((aligned(4)));
static volatile unsigned short caller_state_failure;

#define CHECK_CALLER_STATE(__sp_before)                                       \
  do {                                                                        \
    unsigned short ds, ss, sp, flags;                                         \
    __asm__ volatile("movw %%ds, %0" : "=r"(ds));                           \
    __asm__ volatile("movw %%ss, %0" : "=r"(ss));                           \
    __asm__ volatile("movw %%sp, %0" : "=r"(sp));                           \
    __asm__ volatile("pushfw\n\tpopw %0" : "=r"(flags) : : "memory");     \
    if (ds != 0x1000)                                                         \
      caller_state_failure |= 1;                                              \
    if (ss != 0x2000)                                                         \
      caller_state_failure |= 2;                                              \
    if (sp != (__sp_before))                                                  \
      caller_state_failure |= 4;                                              \
    if ((flags & 0x0600) != 0x0200)                                           \
      caller_state_failure |= 8;                                              \
  } while (0)

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_vector_set(ia16_regs32_t *regs) {
  unsigned short sp_before;
  __asm__ volatile("movw %%sp, %0" : "=r"(sp_before));
  __ia16_intcall32(0x60, regs);
  CHECK_CALLER_STATE(sp_before);
}

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_vector_clear(ia16_regs32_t *regs) {
  unsigned short sp_before;
  __asm__ volatile("movw %%sp, %0" : "=r"(sp_before));
  __ia16_intcall32(0x61, regs);
  CHECK_CALLER_STATE(sp_before);
}

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_e820(ia16_regs32_t *regs) {
  unsigned short sp_before;
  __asm__ volatile("movw %%sp, %0" : "=r"(sp_before));
  __ia16_intcall32(0x15, regs);
  CHECK_CALLER_STATE(sp_before);
}

int intcall32_main(void) {
  caller_state_failure = 0;
  state.eax = 0xa1a1e820UL;
  state.ebx = 0xb2b20000UL;
  state.ecx = 0xc3c35566UL;
  state.edx = 0xd4d4534dUL;
  state.si = 0x99aa;
  state.di = 0xbbcc;
  state.bp = 0xddee;
  state.ds = 0x3000;
  state.es = 0x4000;
  state.flags = 0xffff; /* The input FLAGS word must not replace live FLAGS. */

  call_vector_set(&state);
  if (state.eax != 0x534d4150UL || state.ebx != 0xb2b2beefUL ||
      state.ecx != 0xc3c30018UL || state.edx != 0xd4d4eeffUL)
    return 1;
  if (state.si != 0x9aab || state.di != 0xbbcd || state.bp != 0xddf0)
    return 2;
  if (state.ds != 0x1000)
    return 31;
  if (state.es != 0x1000)
    return 32;
  if ((state.flags & 0x0601) != 0x0601)
    return 33;
  if (caller_state_failure)
    return 40 + caller_state_failure;

  /* Round-trip the first call's EBX continuation into a second BIOS-style
   * request. The second vector clears CF while leaving DF set in its IRET
   * frame, so both carry states and DF cleanup are checked. */
  state.eax = 0xa2a2e820UL;
  state.ecx = 0xc3c35566UL;
  state.edx = 0xd4d4534dUL;
  state.si = 0x99ab;
  state.di = 0xbbcd;
  state.bp = 0xddef;
  state.ds = 0x3000;
  state.es = 0x4000;
  state.flags = 0xffff;
  call_vector_clear(&state);
  if (state.eax != 0x534d4150UL)
    return 51;
  if (state.ebx != 0xb2b20000UL)
    return 52;
  if (state.ecx != 0xc3c30018UL)
    return 53;
  if (state.edx != 0xd4d4eeffUL)
    return 54;
  if (state.si != 0x9aab || state.di != 0xbbcd || state.bp != 0xddf0 ||
      (state.flags & 0x0601) != 0x0600)
    return 6;
  if (caller_state_failure)
    return 74 + caller_state_failure;

  /* Exercise the actual firmware service with its conventional 24-byte
   * E820 buffer in the caller's data segment, while SS remains foreign. */
  state.eax = 0x0000e820UL;
  state.ebx = 0;
  state.ecx = 24;
  state.edx = 0x534d4150UL;
  state.si = 0;
  state.di = (unsigned short)(unsigned long)e820_buffer;
  state.bp = 0;
  state.ds = 0x1000;
  state.es = 0x1000;
  state.flags = 0xffff;
  call_e820(&state);
  if (state.eax != 0x534d4150UL || (state.flags & 1) != 0 ||
      state.ecx < 20 || state.ecx > 24)
    return 8;
  if (!(e820_buffer[8] | e820_buffer[9] | e820_buffer[10] |
        e820_buffer[11] | e820_buffer[12] | e820_buffer[13] |
        e820_buffer[14] | e820_buffer[15]) || e820_buffer[16] == 0)
    return 9;
  if (caller_state_failure)
    return 10;
  return 0;
}
