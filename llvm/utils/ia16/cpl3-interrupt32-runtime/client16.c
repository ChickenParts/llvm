// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static ia16_regs32_t request;

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  unsigned ok = 1;
  for (unsigned seq = 0; seq != 2; ++seq) {
    request = (ia16_regs32_t){.eax = 0x12340006UL + seq,
                             .ebx = 0x2345002bUL,
                             .ecx = 0x34560203UL,
                             .edx = 0x45670405UL,
                             .si = 0x0607,
                             .di = 0x0809,
                             .bp = 0x0a0b,
                             .ds = ClientData,
                             .es = ClientData};
    __ia16_intcall32(0x31, &request);
    ok &= request.eax == 0x1234c001UL + seq && request.ebx == 0x2345002bUL &&
          request.ecx == 0x34560203UL && request.edx == 0x45670405UL &&
          request.si == 0x0607 && request.di == 0x0809 &&
          request.bp == 0x0a0b && (request.flags & 0x3001) == seq;
  }
  client_result = ok ? 0x5a : 0x12;
  request.eax = 0xdec04c00UL;
  __ia16_intcall32(0x31, &request);
  for (;;) {}
}
