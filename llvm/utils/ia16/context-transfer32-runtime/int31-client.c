// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

extern unsigned char monitor_resume_offset[], monitor_fail_offset[],
    monitor_stack_top[];

static volatile unsigned descriptor = 0x80000000;

[[gnu::noinline]] unsigned dispatch(unsigned ip, unsigned cs,
                                    x86_interrupt32_gprs_t *regs) {
  unsigned result = 0x8021;
  unsigned operation = regs->eax & 0xffff;
  if (ip >= 0x10000 && (cs & 0xffff) == 40 &&
      !(__builtin_ia32_readeflags_u32() & 0x600)) {
    if (operation == 0 && (regs->ecx & 0xffff) == 1 &&
        descriptor == 0x80000000) {
      descriptor = 0x27;
      result = descriptor;
    } else if (operation == 1 && descriptor == 0x27 &&
               (regs->ebx & 0xffff) == descriptor) {
      descriptor = 0x80000000;
      result = 0;
      regs->ebx ^= 0x11111111;
      regs->ecx ^= 0x22222222;
      regs->edx ^= 0x33333333;
      regs->esi ^= 0x44444444;
      regs->edi ^= 0x55555555;
      regs->ebp ^= 0x66666666;
    }
  }
  regs->eax = (regs->eax & 0xffff0000) | result;
  return result == 0x8021;
}

[[gnu::interrupt, clang::x86_interrupt_gprs]]
void client_handler(x86_interrupt32_frame_t *frame) {
  unsigned carry = dispatch(frame->eip, frame->cs, x86_interrupt_gprs());
  // Write the return flags directly without exposing the hardware-frame
  // pointer to another function, so dead-store elimination is exercised.
  frame->eflags = (frame->eflags & ~1u) | 0x400u | carry;
}

static unsigned invoke(unsigned operation, unsigned count, unsigned selector,
                       unsigned expected, unsigned carry) {
  x86_intcall32_regs_t regs = {.eax = 0x12340000 | operation,
                              .ebx = 0x23450000 | selector,
                              .ecx = 0x34560000 | count,
                              .edx = 0x456789ab,
                              .esi = 0x56789abc,
                              .edi = 0x6789abcd,
                              .ebp = 0x789abcde,
                              .eflags = 0x41};
  unsigned flags = __builtin_ia32_readeflags_u32();
  x86_intcall32(0x31, &regs);
  unsigned live = __builtin_ia32_readeflags_u32();
  unsigned edit = operation == 1;
  return regs.eax == (0x12340000 | expected) &&
         regs.ebx == ((0x23450000 | selector) ^ (edit ? 0x11111111 : 0)) &&
         regs.ecx == ((0x34560000 | count) ^ (edit ? 0x22222222 : 0)) &&
         regs.edx == (0x456789ab ^ (edit ? 0x33333333 : 0)) &&
         regs.esi == (0x56789abc ^ (edit ? 0x44444444 : 0)) &&
         regs.edi == (0x6789abcd ^ (edit ? 0x55555555 : 0)) &&
         regs.ebp == (0x789abcde ^ (edit ? 0x66666666 : 0)) &&
         (regs.eflags & 0x441) == (0x440 | carry) &&
         (live & 0x600) == (flags & 0x600);
}

[[noreturn]] void client_entry(void) {
  volatile unsigned canary = 0x13c7b297;
  unsigned ok = invoke(0, 1, 0, 0x27, 0) && invoke(1, 0, 0x27, 0, 0) &&
                invoke(0, 0, 0, 0x8021, 1) && canary == 0x13c7b297;
  unsigned long target = (unsigned long)(ok ? monitor_resume_offset
                                            : monitor_fail_offset);
  // This freestanding fixture has no memcpy for the public context wrapper's
  // by-value copy at -O0. The protected-interrupt calls use their public API.
  __builtin_x86_context_transfer32(0, 0, 0, 0, 0, 0, 0, 16, 24, 0, 0, target,
                                    8, 2, (unsigned long)monitor_stack_top, 32);
}
