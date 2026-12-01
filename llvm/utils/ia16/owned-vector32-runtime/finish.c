// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

[[noreturn, gnu::section(".start")]] void _start(void) {
  static const char recovered[] = "DOS_SENTINEL\r\n";
  for (unsigned i = 0; i < sizeof(recovered) - 1; ++i)
    __builtin_ia16_outb(0xe9, recovered[i]);
  __builtin_ia16_outb(0xf4, 0);
  for (;;)
    __builtin_ia16_hlt();
}
