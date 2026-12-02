// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static ia16_regs32_t request;

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  __builtin_ia16_cli();
  __builtin_ia16_sti();

  // The DS load in the interrupt primitive faults before it executes INT31.
  // The exception handler skips that load and leaves the original DS intact.
  request = (ia16_regs32_t){.eax = 0x12345678UL,
                             .ds = 0x5b,
                             .es = ClientData};
  __ia16_intcall32(0x31, &request);
  client_result = request.eax == 0xabcdef01UL && (request.flags & 1)
                      ? 0x5a
                      : 0x12;
  request.eax = 0xdec04c00UL;
  __ia16_intcall32(0x31, &request);
  for (;;) {}
}
