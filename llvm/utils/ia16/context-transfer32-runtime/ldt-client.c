// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

#define LDT_GDT_SELECTOR 56
#define LDT_DATA_SELECTOR 12
#define LDT_ALIAS_DELTA 0x1000UL

extern unsigned char monitor_resume_offset[], monitor_fail_offset[],
    monitor_stack_top[];

volatile unsigned long ldt_probe;
volatile unsigned ldt_result;
volatile unsigned char ldt_stack[1024] __attribute__((aligned(16)));
static volatile unsigned selector_roundtrip;

struct interrupt_frame {
  unsigned long eip, cs, eflags;
};

[[gnu::interrupt]] void client_handler(struct interrupt_frame *frame) {
  unsigned bad = frame->eip < 0x10000UL || (frame->cs & 0xffffUL) != 40 ||
                 (frame->eflags & 0x0fd7UL) != 0x47UL;
  x86_context32_t state = {.ds = 16,
                           .es = 24,
                           .fs = 0,
                           .gs = 0,
                           .eip = (unsigned long)(bad ? monitor_fail_offset
                                                      : monitor_resume_offset),
                           .cs = 8,
                           .eflags = 2,
                           .esp = (unsigned long)monitor_stack_top,
                           .ss = 32};
  x86_context_transfer32(state);
}

[[gnu::noinline]] static void ldt_access(void) {
  volatile unsigned long *probe =
      (volatile unsigned long *)((unsigned long)&ldt_probe - LDT_ALIAS_DELTA);
  volatile unsigned *result =
      (volatile unsigned *)((unsigned long)&ldt_result - LDT_ALIAS_DELTA);
  volatile unsigned *selector_check =
      (volatile unsigned *)((unsigned long)&selector_roundtrip - LDT_ALIAS_DELTA);
  volatile unsigned char *stack = (volatile unsigned char *)
      ((unsigned long)ldt_stack - LDT_ALIAS_DELTA);
  unsigned long before = *probe;
  *probe = 0x2468ace0UL;
  unsigned long after = *probe;
  *result = *selector_check && before == 0x11223344UL &&
                    after == 0x2468ace0UL && stack[0] == 0x3c &&
                    stack[1023] == 0xa5
                ? 1
                : 0;
  __builtin_ia32_writeeflags_u32(0x47);
  __builtin_debugtrap();
  for (;;) __builtin_trap();
}

[[noreturn]] void client_entry(void) {
  selector_roundtrip = x86_sldt() == LDT_GDT_SELECTOR;
  x86_lldt(0);
  selector_roundtrip &= x86_sldt() == 0;
  x86_lldt(LDT_GDT_SELECTOR);
  selector_roundtrip &= x86_sldt() == LDT_GDT_SELECTOR;

  x86_context32_t state = {.eax = 0x12345678UL,
                           .ebx = 0x23456789UL,
                           .ecx = 0x3456789aUL,
                           .edx = 0x456789abUL,
                           .esi = 0x56789abcUL,
                           .edi = 0x6789abcdUL,
                           .ebp = 0x789abcdeUL,
                           .ds = LDT_DATA_SELECTOR,
                           .es = LDT_DATA_SELECTOR,
                           .fs = 0,
                           .gs = 0,
                           .eip = (unsigned long)ldt_access,
                           .cs = 40,
                           .eflags = 0x47,
                           .esp = (unsigned long)&ldt_stack[1008] -
                                  LDT_ALIAS_DELTA,
                           .ss = LDT_DATA_SELECTOR};
  x86_context_transfer32(state);
  __builtin_trap();
}
