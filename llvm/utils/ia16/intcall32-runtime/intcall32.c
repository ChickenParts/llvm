// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

static ia16_regs32_t state;
static unsigned char e820_buffer[24] __attribute__((aligned(4)));
static volatile unsigned short gpr_failure;
static volatile struct {
  unsigned short cs, ds, es, ss, sp, flags;
} machine_before, machine_after;

#define GPR_PROBE_BEGIN()                                                     \
  register unsigned short reg_ax asm("ax") = 0x1111;                        \
  register unsigned short reg_bx asm("bx") = 0x2222;                        \
  register unsigned short reg_cx asm("cx") = 0x3333;                        \
  register unsigned short reg_dx asm("dx") = 0x4444;                        \
  register unsigned short reg_si asm("si") = 0x5555;                        \
  register unsigned short reg_di asm("di") = 0x6666;                        \
  __asm__ volatile("" : "+a"(reg_ax), "+b"(reg_bx), "+c"(reg_cx),       \
                   "+d"(reg_dx), "+S"(reg_si), "+D"(reg_di))

#define GPR_PROBE_END()                                                       \
  __asm__ volatile("" : "+a"(reg_ax), "+b"(reg_bx), "+c"(reg_cx),        \
                   "+d"(reg_dx), "+S"(reg_si), "+D"(reg_di));              \
  if (reg_ax != 0x1111 || reg_bx != 0x2222 || reg_cx != 0x3333 ||            \
      reg_dx != 0x4444 || reg_si != 0x5555 || reg_di != 0x6666)              \
    gpr_failure = 1

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_vector_set(ia16_regs32_t *regs) {
  GPR_PROBE_BEGIN();
  __ia16_intcall32(0x60, regs);
  GPR_PROBE_END();
}

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_vector_clear(ia16_regs32_t *regs) {
  GPR_PROBE_BEGIN();
  __ia16_intcall32(0x61, regs);
  GPR_PROBE_END();
}

__attribute__((target("arch=i386,no-x87"), noinline, used))
static void call_e820(ia16_regs32_t *regs) {
  __ia16_intcall32(0x15, regs);
}

#define READ_MACHINE_STATE(__state)                                           \
  do {                                                                        \
    __asm__ volatile("movw %%cs, %0" : "=m"((__state).cs));                 \
    __asm__ volatile("movw %%ds, %0" : "=m"((__state).ds));                 \
    __asm__ volatile("movw %%es, %0" : "=m"((__state).es));                 \
    __asm__ volatile("movw %%ss, %0" : "=m"((__state).ss));                 \
    __asm__ volatile("movw %%sp, %0" : "=m"((__state).sp));                 \
    __asm__ volatile("pushfw\n\tpopw %0" : "=m"((__state).flags)           \
                     : : "memory");                                          \
  } while (0)

static int check_caller_state(unsigned short cs, unsigned short ds,
                              unsigned short es, unsigned short ss,
                              unsigned short sp, unsigned short after_cs,
                              unsigned short after_ds, unsigned short after_es,
                              unsigned short after_ss, unsigned short after_sp,
                              unsigned short flags) {
  if (cs != after_cs || ds != after_ds || es != after_es || ss != after_ss ||
      sp != after_sp)
    return 1;
  if (ds != cs || es != 0x4000 || ss != 0x2000 || ds == ss)
    return 2;
  if ((flags & 0x0600) != 0x0200)
    return 3;
  return 0;
}

int intcall32_main(void) {
  int caller_status;

  gpr_failure = 0;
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

  READ_MACHINE_STATE(machine_before);
  call_vector_set(&state);
  READ_MACHINE_STATE(machine_after);
  if (state.eax != 0x534d4150UL || state.ebx != 0xb2b2beefUL ||
      state.ecx != 0xc3c30018UL || state.edx != 0xd4d4eeffUL)
    return 1;
  if (state.si != 0x9aab || state.di != 0xbbcd || state.bp != 0xddf0)
    return 2;
  if (state.ds != machine_before.cs)
    return 31;
  if (state.es != machine_before.cs)
    return 32;
  if ((state.flags & 0x0601) != 0x0601)
    return 33;
  caller_status = check_caller_state(
      machine_before.cs, machine_before.ds, machine_before.es,
      machine_before.ss, machine_before.sp, machine_after.cs,
      machine_after.ds, machine_after.es, machine_after.ss, machine_after.sp,
      machine_after.flags);
  if (caller_status || gpr_failure)
    return 4;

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
  READ_MACHINE_STATE(machine_before);
  call_vector_clear(&state);
  READ_MACHINE_STATE(machine_after);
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
  caller_status = check_caller_state(
      machine_before.cs, machine_before.ds, machine_before.es,
      machine_before.ss, machine_before.sp, machine_after.cs,
      machine_after.ds, machine_after.es, machine_after.ss, machine_after.sp,
      machine_after.flags);
  if (caller_status || gpr_failure)
    return 7;

  /* Exercise the actual firmware service with its conventional 24-byte
   * E820 buffer in the caller's data segment, while SS remains foreign. */
  state.eax = 0x0000e820UL;
  state.ebx = 0;
  state.ecx = 24;
  state.edx = 0x534d4150UL;
  state.si = 0;
  state.di = (unsigned short)(unsigned long)e820_buffer;
  state.bp = 0;
  state.ds = machine_after.ds;
  state.es = machine_after.ds;
  state.flags = 0xffff;
  READ_MACHINE_STATE(machine_before);
  call_e820(&state);
  READ_MACHINE_STATE(machine_after);
  if (state.eax != 0x534d4150UL || (state.flags & 1) != 0 ||
      state.ecx < 20 || state.ecx > 24)
    return 8;
  if (!(e820_buffer[8] | e820_buffer[9] | e820_buffer[10] |
        e820_buffer[11] | e820_buffer[12] | e820_buffer[13] |
        e820_buffer[14] | e820_buffer[15]) || e820_buffer[16] == 0)
    return 9;
  caller_status = check_caller_state(
      machine_before.cs, machine_before.ds, machine_before.es,
      machine_before.ss, machine_before.sp, machine_after.cs,
      machine_after.ds, machine_after.es, machine_after.ss, machine_after.sp,
      machine_after.flags);
  if (caller_status)
    return 10;
  return 0;
}
