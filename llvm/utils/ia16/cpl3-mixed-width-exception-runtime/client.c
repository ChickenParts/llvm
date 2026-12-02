// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));

void switch_to_stack16(void);
void switch_to_stack32(void);
void trigger_nonpresent_ds(void);

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  // The first and last real #GPs use SS.B=1. In between, the helper keeps the
  // same stack bytes while changing only SS.B and the high half of ESP.
  __builtin_ia16_cli();
  switch_to_stack16();
  trigger_nonpresent_ds();
  switch_to_stack32();
  client_result = 0x5a;
  __builtin_ia16_cli();
  client_result = 0x12;
  for (;;)
    __builtin_ia16_hlt();
}
