// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>
[[noreturn, gnu::section(".start")]] void _start(void) {
  __builtin_ia16_outb(0xf4, 0);
  for (;;) __builtin_ia16_hlt();
}
