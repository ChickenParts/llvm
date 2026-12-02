// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86interruptintrin.h>

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static x86_intcall32_regs_t request;

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  client_result = 0x5a;
  request.eax = 0xdec04c00u;
  x86_intcall32(0x31, &request);
  __builtin_trap();
}
