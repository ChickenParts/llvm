// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

enum {
  CLIENT_STACK_SIZE = 1024,
  CLIENT_STACK_LOW = 0x11000,
  CLIENT_TRANSFER_ESP = CLIENT_STACK_LOW + 0x300,
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  SEL_ALT_CLIENT_SS = 112
};

volatile unsigned char client_release;
volatile unsigned client_result;
volatile unsigned client_gp_repair_ok;
volatile unsigned client_gp_redirect_ok;
volatile unsigned client_gp_fell_through;
volatile unsigned client_ss_landing_ok;
static x86_intcall32_regs_t client_request;
volatile unsigned char client_stack[CLIENT_STACK_SIZE]
    __attribute__((section(".client_stack"), aligned(16)));

extern unsigned char client_redirect_low[], client_ss_landing_low[];
[[noreturn]] void client_ss_transfer(void);

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  unsigned repaired = 0;
  x86_lldt(0x60);
  if (x86_sldt() == 0x60)
    repaired = 1;
  x86_lldt(0);
  if (x86_sldt() != 0)
    repaired = 0;
  client_gp_repair_ok = repaired;

  /* The second invalid LLDT is redirected by the provider's #GP body to
   * client_redirect_landing. Falling through is recorded as a failure. */
  x86_lldt(0x68);
  client_gp_fell_through = 1;
  __builtin_trap();
}

[[noreturn, gnu::noinline]] void client_redirect_landing(void) {
  client_gp_redirect_ok = 1;
  /* The transfer builtin reads its staged record through DS. Enter a tiny
   * provider gate first so the next C helper starts with compatible DS/SS
   * bases, then transfers back to this client's independent stack selector. */
  client_request.eax = 0x375;
  client_request.ebx = 0;
  client_request.ecx = 0;
  client_request.edx = 0;
  client_request.esi = 0;
  client_request.edi = 0;
  client_request.ebp = 0;
  client_request.eflags = 2;
  x86_intcall32(0x30, &client_request);
  __builtin_trap();
}

[[noreturn, gnu::noinline]] void client_ss_transfer(void) {
  /* This is the fieldwise C builtin underlying x86_context_transfer32. The
   * public aggregate macro copies its 56-byte record at -O0; passing fields
   * directly keeps this zero-runtime fixture linkable in every lane. */
  __builtin_x86_context_transfer32(
      0x13572468, 0x24681357, 0xdeadbeef, 0x0badf00d,
      0x55667788, 0x11223344, 0x76543210,
      SEL_CLIENT_DATA, SEL_ALT_CLIENT_SS, SEL_CLIENT_DATA, SEL_CLIENT_SS,
      0x10000UL + (unsigned long)client_ss_landing_low,
      SEL_CLIENT_CODE, 2, CLIENT_TRANSFER_ESP,
      SEL_ALT_CLIENT_SS);
}

[[noreturn, gnu::noinline]] void client_ss_landing(void) {
  client_ss_landing_ok =
      client_gp_repair_ok && client_gp_redirect_ok &&
      !client_gp_fell_through;
  client_result = client_ss_landing_ok;

  client_request.eax = 0x4c01;
  client_request.ebx = 0x11112222;
  client_request.ecx = 0x33334444;
  client_request.edx = 0x55556666;
  client_request.esi = 0x77778888;
  client_request.edi = 0x9999aaaa;
  client_request.ebp = 0xbbbbcccc;
  client_request.eflags = 2;
  x86_intcall32(0x21, &client_request);
  client_result = 0;
  __builtin_trap();
}
