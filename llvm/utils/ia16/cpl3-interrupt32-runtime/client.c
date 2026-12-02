// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86interruptintrin.h>

#if CPL3_FAR_RETURN
extern unsigned far_return_test(void);
[[clang::x86_far_return32]] void state_noop(void) {}
#endif

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static x86_intcall32_regs_t request;

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  unsigned ok = 1;
#if CPL3_FAR_RETURN
  ok &= far_return_test();
#endif
  for (unsigned seq = 0; seq != 2; ++seq) {
    request = (x86_intcall32_regs_t){.eax = 0x12340006 + seq,
                                     .ebx = 0x2345002b,
                                     .ecx = 0x34560203,
                                     .edx = 0x45670405,
                                     .esi = 0x56780607,
                                     .edi = 0x67890809,
                                     .ebp = 0x789a0a0b,
                                     .eflags = 1};
    x86_intcall32(0x31, &request);
    ok &= request.eax == (0x1234c001 + seq) && request.ebx == 0x2345002b &&
          request.ecx == 0x34560203 && request.edx == 0x45670405 &&
          request.esi == 0x56780607 && request.edi == 0x67890809 &&
          request.ebp == 0x789a0a0b && (request.eflags & 0x3001) == seq;
  }
  client_result = ok ? 0x5a : 0x12;
  request.eax = 0xdec04c00;
  x86_intcall32(0x31, &request);
  __builtin_trap();
}

[[clang::x86_cpl3_interrupt_thunk(0x31)]]
void callback_return(void) {}

struct callback_frame {
  unsigned eip, cs, eflags;
};

[[gnu::interrupt]] void client_callback(struct callback_frame *) {
  client_result = client_result == 0x5a ? 0x6b : 0x13;
}
