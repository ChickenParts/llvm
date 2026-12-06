// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static const volatile unsigned char bytes[] __attribute__((aligned(2))) = {
    0, 0x34, 0x12, 0};
static ia16_regs32_t request;
typedef unsigned short __attribute__((aligned(1), may_alias)) unaligned_word;

static __attribute__((always_inline)) inline unsigned short read_unaligned(void) {
  return *(const volatile unaligned_word *)(bytes + 1);
}

[[noreturn]] static void finish(void) {
  request.eax = 0xdec04c00UL;
  request.ds = request.es = ClientData;
  __ia16_intcall32(0x31, &request);
  for (;;) {}
}

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  // The first resume requests AC. This load must fault.
  client_result = (unsigned char)read_unaligned();
  finish();
}

[[noreturn]] void client_second_alignment(void) {
  // The first #AC handler edits EIP and resumes with AC still set.
  client_result = (unsigned char)read_unaligned();
  finish();
}

[[noreturn]] void client_after_alignment(void) {
  // The second #AC handler clears AC and requests an edited continuation.
  unsigned long flags = __ia16_read_eflags();
  client_result = !(flags & 0x1e7000UL) && read_unaligned() == 0x1234
                      ? 0x5a
                      : 0x12;
  finish();
}
