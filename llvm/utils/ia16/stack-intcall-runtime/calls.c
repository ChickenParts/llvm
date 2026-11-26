// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

extern unsigned short image[12];
extern volatile unsigned short phase, expected_ss, expected_sp;
extern volatile unsigned short observed, failed, nested_ok;
ia16_regs_t regs;
ia16_suspended_stack_t suspended;
volatile unsigned short ax_only;

__attribute__((noinline)) static int invoke(unsigned short ss,
                                            unsigned short sp) {
  unsigned short old_ss, old_ds, old_sp, old_flags, new_ss, new_ds, new_sp,
      flags;
  __asm__ volatile("movw %%ss,%0; movw %%ds,%1; movw %%sp,%2; pushfw; popw %3"
                   : "=r"(old_ss), "=r"(old_ds), "=r"(old_sp), "=r"(old_flags));
  expected_ss = ss;
  expected_sp = sp;
  regs = (ia16_regs_t){.ax = 0xa111,
                       .bx = 0xb222,
                       .cx = 0xc333,
                       .dx = 0xd444,
                       .si = 0xe555,
                       .di = 0xf666,
                       .bp = 0x1777,
                       .ds = 0x4444,
                       .es = 0x5555,
                       .flags = 0x0202};
  unsigned short ax;
  if (ax_only)
    ax = __ia16_intcall_on_stack_ax(0x60, ss, sp, image, 12, &regs,
                                    &suspended);
  else {
    __ia16_intcall_on_stack(0x60, ss, sp, image, 12, &regs, &suspended);
    ax = 0;
  }
  __asm__ volatile("movw %%ss,%0; movw %%ds,%1; movw %%sp,%2; pushfw; popw %3"
                   : "=r"(new_ss), "=r"(new_ds), "=r"(new_sp), "=r"(flags));
  if (old_ss != new_ss || old_ds != new_ds || old_sp != new_sp ||
      (flags & 0x0200) != (old_flags & 0x0200) || (flags & 0x0400))
    return 1;
  if (ax_only) {
    if (ax != 0x1111 || regs.ax != 0xa111 || regs.bx != 0xb222 ||
        regs.cx != 0xc333 || regs.dx != 0xd444 || regs.si != 0xe555 ||
        regs.di != 0xf666 || regs.bp != 0x1777 || regs.ds != 0x4444 ||
        regs.es != 0x5555 || regs.flags != 0x0202)
      return 2;
  } else if (regs.ax != 0x1111 || regs.bx != 0x2222 || regs.cx != 0x3333 ||
             regs.dx != 0x4444 || regs.si != 0x5555 || regs.di != 0x6666 ||
             regs.bp != 0x7777 || regs.ds != 0x8888 || regs.es != 0x9999 ||
             (regs.flags & 0x0601) != 0x0401)
    return 2;
  if (suspended.ss != old_ss || !suspended.sp || suspended.sp > old_sp)
    return 3;
  return 0;
}

int stack_int_main(void) {
  int result = invoke(0x3000, 0xff00);
  if (result)
    return result;
  result = invoke(0x3000, 0);
  if (result)
    return result + 3;
  phase = 1;
  result = invoke(0x3000, 0xff00);
  if (result || !nested_ok)
    return 7;
  phase = 0;
  ax_only = 1;
  result = invoke(0x3000, 0xff00);
  if (result)
    return result + 8;
  result = invoke(0x3000, 0);
  if (result)
    return result + 11;
  phase = 1;
  result = invoke(0x3000, 0xff00);
  if (result || !nested_ok)
    return 15;
  phase = 0;
  return failed || observed != 8 ? 16 : 0;
}

int stack_int_nested(void) {
  int result = invoke(0x4000, 0x8000);
  nested_ok = result == 0;
  return result;
}

int stack_int_abandon(void) {
  phase = 2;
  ax_only = 0;
  (void)invoke(0x3000, 0xff00);
  return 9; // The handler must unwind directly to the caller IRET frame.
}

int stack_int_fresh(void) {
  phase = 0;
  ax_only = 0;
  return invoke(0x3000, 0xff00);
}

int stack_int_ax_abandon(void) {
  phase = 3;
  ax_only = 1;
  (void)invoke(0x3000, 0xff00);
  return 17; // The handler must unwind directly to the caller IRET frame.
}

int stack_int_ax_fresh(void) {
  phase = 0;
  ax_only = 1;
  return invoke(0x3000, 0xff00);
}
