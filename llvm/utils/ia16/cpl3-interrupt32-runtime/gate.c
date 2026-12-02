// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char client_stack_top_offset[];
extern void client_entry(void);

unsigned char provider_stack[ProviderStackSize] __attribute__((aligned(16)));
unsigned char launch_stack[1024] __attribute__((aligned(16)));
volatile unsigned char provider_result;
volatile unsigned provider_client_esps[3];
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
  x86_enter_cpl3_32(client);
}

[[clang::x86_owned_cpl3_interrupt32(ProviderData, ProviderData)]]
void provider_gate(x86_owned_cpl3_interrupt32_state_t *state) {
  volatile unsigned provider_local = 0xc01d0000u | visits;
  unsigned local = (unsigned)&provider_local;
  unsigned stack = (unsigned)provider_stack;
  unsigned client_top = (unsigned)client_stack_top_offset;
  if (visits < 3)
    provider_client_esps[visits] = state->esp;
  failure |= local <= stack || local >= stack + ProviderStackSize - 16;
  failure |= state->cs != ClientCode || state->ss != ClientStack ||
             state->ds != ClientData || state->es != ClientData ||
             state->fs != ClientData || state->gs != ClientStack ||
             state->esp > client_top || state->esp < client_top - 256 ||
             state->eip < (unsigned)client_entry ||
             state->eip >= (unsigned)client_entry + 0x800 ||
             (state->eflags & 0x3000) != 0;

  if (state->eax == 0xdec04c00u) {
    provider_result = visits == 2 && !failure ? 0xc3 : 0x33;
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
             state->ebp != 0x789a0a0bu || (state->eflags & 1u) == 0;
  state->eax = 0x1234c001u + visits;
  state->eflags = (state->eflags & ~1u) | visits | 0x3000u;
  state->ss = 0xffffu;
  state->esp = 0xdeadbeefu;
  state->cs = 0xffffu;
  state->eip = 0xdeadbeefu;
  ++visits;
}
