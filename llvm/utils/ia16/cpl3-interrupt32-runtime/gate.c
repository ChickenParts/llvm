// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char client_stack_top_offset[];
extern void client_entry(void);
#if !CPL3_STACK16
[[clang::x86_cpl3_interrupt_thunk(0x31)]] void callback_return(void);
#endif
extern unsigned char client_callback_offset[];
extern unsigned char client_stack_provider_offset[];

unsigned char provider_stack[ProviderStackSize] __attribute__((aligned(16)));
unsigned char launch_stack[1024] __attribute__((aligned(16)));
volatile unsigned char provider_result;
volatile unsigned provider_client_esps[4];
static unsigned visits;
static unsigned failure;

[[noreturn]] void provider_start(void) {
  x86_ltr(TaskSelector);
  if (x86_str() != TaskSelector)
    failure = 1;
  x86_context32_t client = {.cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack,
                            .ss = ClientStack,
                            .eip = (unsigned long)client_entry,
                            .esp = (unsigned long)client_stack_top_offset,
                            .eflags = 2};
#if CPL3_STACK16
  client.esp |= 0xa5c30000u;
  client.esi = 0x56780000u;
  client.edi = 0x67890000u;
  client.ebp = 0x789a0000u;
  x86_enter_cpl3_16(client, ReturnStack);
#else
  x86_enter_cpl3_32(client);
#endif
}

#if !CPL3_STACK16
[[noreturn]] static void launch_callback(void) {
  // The DPL3 callback consumes this same-CPL IRETD frame. Its code and
  // stack selectors deliberately have different descriptor bases.
  volatile unsigned *frame =
      (volatile unsigned *)(client_stack_provider_offset + ClientStackTop - 12);
  frame[0] = (unsigned)callback_return;
  frame[1] = ClientCode;
  frame[2] = 0x403; // DF, CF and the reserved fixed bit.
  x86_context32_t client = {.eax = 0xa1020304,
                            .ebx = 0xb5060708,
                            .ecx = 0xc90a0b0c,
                            .edx = 0xdd0e0f10,
                            .esi = 0xe1121314,
                            .edi = 0xf5161718,
                            .ebp = 0x091a1b1c,
                            .cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack,
                            .ss = ClientStack,
                            .eip = (unsigned)client_callback_offset,
                            .esp = (unsigned)client_stack_top_offset - 12,
                            .eflags = 2};
  x86_enter_cpl3_32(client);
}

#endif

#if CPL3_STACK16
[[clang::x86_owned_cpl3_interrupt32_stack16(ProviderData, ProviderData,
                                           ReturnStack)]]
#else
[[clang::x86_owned_cpl3_interrupt32(ProviderData, ProviderData)]]
#endif
void provider_gate(x86_owned_cpl3_interrupt32_state_t *state) {
  volatile unsigned provider_local = 0xc01d0000u | visits;
  unsigned local = (unsigned)&provider_local;
  unsigned stack = (unsigned)provider_stack;
  unsigned client_top = (unsigned)client_stack_top_offset;
  unsigned client_sp = state->esp;
#if CPL3_STACK16
  failure |= (client_sp >> 16) != 0xa5c3;
  client_sp &= 0xffff;
#endif
  if (visits < 4)
    provider_client_esps[visits] = state->esp;
  failure |= local <= stack || local >= stack + ProviderStackSize - 16;
  failure |= state->cs != ClientCode || state->ss != ClientStack ||
             state->ds != ClientData || state->es != ClientData ||
             state->fs != ClientData || state->gs != ClientStack ||
             client_sp > client_top || client_sp < client_top - 256 ||
             state->eip < (unsigned)client_entry ||
             state->eip >= (unsigned)client_entry + 0x800 ||
             (state->eflags & 0x3000) != 0;

#if CPL3_STACK16
  if (state->eax == 0xdec04c00u && visits == 2) {
#else
  if (state->eax == 0xdec04c00u && visits == 2) {
    ++visits;
    launch_callback();
  }

  if (visits == 3) {
    failure |= state->eip != (unsigned)callback_return + 2 ||
               state->esp != client_top || state->eflags != 0x403 ||
               state->eax != 0xa1020304 || state->ebx != 0xb5060708 ||
               state->ecx != 0xc90a0b0c || state->edx != 0xdd0e0f10 ||
               state->esi != 0xe1121314 || state->edi != 0xf5161718 ||
               state->ebp != 0x091a1b1c;
#endif
    provider_result = failure ? 0x33 : 0xc3;
    x86_context32_t monitor = {.cs = MonitorCode,
                               .ds = MonitorData,
                               .es = MonitorData,
                               .ss = MonitorData,
                               .eip = (unsigned long)monitor_resume_offset,
                               .esp = (unsigned long)monitor_stack_top,
                               .eflags = 2};
    x86_context_transfer32(monitor);
  }

  failure |= state->eax != 0x12340006u + visits || state->ebx != 0x2345002bu ||
             state->ecx != 0x34560203u || state->edx != 0x45670405u ||
             state->esi != 0x56780607u || state->edi != 0x67890809u ||
             state->ebp != 0x789a0a0bu;
#if !CPL3_STACK16
  failure |= (state->eflags & 1u) == 0;
#endif
  state->eax = 0x1234c001u + visits;
  state->eflags = (state->eflags & ~1u) | visits | 0x3000u;
  state->ss = 0xffffu;
  state->esp = 0xdeadbeefu;
  state->cs = 0xffffu;
  state->eip = 0xdeadbeefu;
  ++visits;
}
