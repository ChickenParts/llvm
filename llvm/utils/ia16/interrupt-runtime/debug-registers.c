// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

[[noreturn, gnu::section(".start")]] void _start(void) {
  unsigned short flags = __ia16_read_flags();
  __builtin_ia16_cli();
  unsigned long old_dr7 = __readdr(7);
  unsigned long old_dr0 = __readdr(0);
  __writedr(7, 0x400u);
  __writedr(0, 0xa5a50f25ul);
  unsigned long observed = __readdr(0);

  // Arm an execution breakpoint at a linear address outside the DOS guest,
  // then verify that the real-mode cleanup sequence clears its enables.
  __writedr(7, 0x401u);
  unsigned long enabled = __readdr(7) & 0xff;
  __writedr(7, 0x400u);
  unsigned long disabled = __readdr(7) & 0xff;
  __writedr(0, old_dr0);
  __writedr(7, old_dr7);
  __ia16_write_flags(flags);

  unsigned result = observed != 0xa5a50f25ul || enabled != 1 || disabled != 0;
  const char *message = result ? "IA16_DR_FAIL\n" : "IA16_DR_PASS\n";
  while (*message)
    __builtin_ia16_outb(0xe9, *message++);
  __builtin_ia16_outb(0xf4, result);
  for (;;)
    __builtin_ia16_hlt();
}
