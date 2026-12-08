// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

static volatile unsigned phase, faults, failed;

[[gnu::interrupt]] static void invalid_opcode(ia16_interrupt_frame_ptr_t frame) {
  const volatile unsigned short __far *instruction =
      (const volatile unsigned short __far *)
          __builtin_ia16_mkfp(frame->cs, frame->ip);
  failed |= phase != faults + 1 || *instruction != 0x0b0f;
  ++faults;
  frame->ip += 2;
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  volatile unsigned long __far *vector =
      (volatile unsigned long __far *)__builtin_ia16_mkfp(0, 6 * 4);
  unsigned long old_vector = *vector;
  unsigned short cs = __builtin_ia16_read_cs();
  __builtin_ia16_cli();
  *vector = __builtin_ia16_mkfp(cs, (unsigned short)(void *)invalid_opcode);
  unsigned short before = __ia16_read_stack_pointer();
  phase = 1;
  __builtin_ia16_ud2();
  phase = 2;
  __builtin_ia16_ud2();
  unsigned short after = __ia16_read_stack_pointer();
  *vector = old_vector;
  __builtin_ia16_sti();
  unsigned result = failed || faults != 2 || before != after;
  const char *message = result ? "UD2_FAIL\n" : "UD2_PASS\n";
  while (*message)
    __builtin_ia16_outb(0xe9, *message++);
  __builtin_ia16_outb(0xf4, result);
  for (;;)
    __builtin_ia16_hlt();
}
