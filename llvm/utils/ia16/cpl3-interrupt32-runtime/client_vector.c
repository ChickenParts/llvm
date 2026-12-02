// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"

#if CPL3_STACK16
#include <ia16intrin.h>
static ia16_regs32_t request;
#define CALL_VECTOR(V) __ia16_intcall32(V, &request)
#define RETURNED_FLAGS request.flags
#else
#include <x86interruptintrin.h>
static x86_intcall32_regs_t request;
#define CALL_VECTOR(V) x86_intcall32(V, &request)
#define RETURNED_FLAGS request.eflags
#endif
#if CPL3_MIXED_STACK
extern void switch_to_stack16(void);
extern void switch_to_stack32(void);
#endif

volatile unsigned char client_result;
volatile unsigned char client_irq_signal;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
#if CPL3_STACK16
  request.ds = request.es = ClientData;
#endif
  unsigned ok = 1;
#define CHECK_VECTOR(V)                                                        \
  do {                                                                         \
    request.eax = 0x39300000UL + (V);                                           \
    request.ebx = 0x31415926UL;                                                 \
    CALL_VECTOR(V);                                                            \
    ok &= request.eax == 0x39310000UL + (V) &&                                 \
          request.ebx == 0x31415926UL && (RETURNED_FLAGS & 1);                  \
  } while (0)
  CHECK_VECTOR(0x00);
#if CPL3_MIXED_STACK
  switch_to_stack16();
#endif
  CHECK_VECTOR(0x7f);
  CHECK_VECTOR(0x80);
#if CPL3_MIXED_STACK
  switch_to_stack32();
#endif
  CHECK_VECTOR(0xff);
#undef CHECK_VECTOR

  while (!client_irq_signal) {}
  client_result = ok ? 0x5a : 0x12;
  request.eax = 0xdec04c00UL;
  CALL_VECTOR(0x31);
  for (;;) {}
}
