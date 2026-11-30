// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>

extern unsigned char monitor_resume_offset[], monitor_fail_offset[],
    monitor_stack_top[];
struct interrupt_frame {
  unsigned long eip, cs, eflags;
};
[[gnu::interrupt]] void client_handler(struct interrupt_frame *frame) {
  x86_context32_t state = {0};
  unsigned bad = frame->eip < 0x10000UL || (frame->cs & 0xffffUL) != 40 ||
                 (frame->eflags & 0x0fd7UL) != 0x47UL;
  state.ds = 16;
  state.es = 24;
  state.ss = 32;
  state.cs = 8;
  state.esp = (unsigned long)monitor_stack_top;
  state.eip =
      (unsigned long)(bad ? monitor_fail_offset : monitor_resume_offset);
  state.eflags = 2;
  x86_context_transfer32(state);
}
[[noreturn]] void client_entry(void) {
  __builtin_debugtrap();
  for (;;)
    __builtin_trap();
}
