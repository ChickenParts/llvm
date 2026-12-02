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
volatile unsigned provider_faults[3][4];
static unsigned visits;
static unsigned failure;

[[clang::x86_owned_cpl3_exception32_stack16(ProviderData, ProviderData,
                                           ReturnStack)]]
void mixed_width_fault(x86_owned_cpl3_exception32_state_t *state,
                       unsigned error) {
  volatile unsigned local_probe = visits;
  unsigned local = (unsigned)&local_probe;
  unsigned stack = (unsigned)provider_stack;
  unsigned client_esp = state->esp;
  const unsigned char *instruction =
      (const unsigned char *)(0x10000u + state->eip);
  unsigned top = (unsigned)client_stack_top_offset;

  failure |= local < stack || local >= stack + ProviderStackSize - 16;
  failure |= state->cs != ClientCode || state->ds != ClientData ||
             state->es != ClientData || state->fs != ClientData ||
             state->gs != ClientStack32 ||
             (state->eflags & 0x3000u) != 0;
  if (visits < 3) {
    provider_faults[visits][0] = state->ss;
    provider_faults[visits][1] = state->esp;
    provider_faults[visits][2] = error;
    provider_faults[visits][3] = state->eip;
  } else {
    failure |= 1;
  }

  if (visits == 0) {
    failure |= error != 0 || state->ss != ClientStack32 ||
               (client_esp >> 16) != 0 || client_esp > top ||
               client_esp < top - 256 || *instruction != 0xfa;
    ++state->eip; // Skip the real CLI that raised #GP(0).
  } else if (visits == 1) {
    failure |= error != NonPresentData || state->ss != ClientStack16 ||
               (client_esp >> 16) != 0xa5c3u ||
               (client_esp & 0xffffu) > top ||
               (client_esp & 0xffffu) < top - 256 ||
               instruction[0] != 0x8e || instruction[1] != 0xd8;
    state->eip += 2; // Skip the test-only MOV DS that raised #NP.
  } else {
    failure |= visits != 2 || error != 0 || state->ss != ClientStack32 ||
               (client_esp >> 16) != 0 || client_esp > top ||
               client_esp < top - 256 || *instruction != 0xfa;
    provider_result = failure ? 0x12 : 0xc3;
    x86_context32_t monitor = {.cs = MonitorCode,
                               .ds = MonitorData,
                               .es = MonitorData,
                               .ss = MonitorData,
                               .eip = (unsigned long)monitor_resume_offset,
                               .esp = (unsigned long)monitor_stack_top,
                               .eflags = 2};
    x86_context_transfer32(monitor);
  }

  // The alias-backed return must use the CPU frame, not caller edits to the
  // structural state. All three frames therefore exercise the same rule.
  state->ss = 0xffffu;
  state->esp = 0xdeadbeefu;
  state->cs = 0xffffu;
  ++visits;
}

[[noreturn]] void provider_start(void) {
  x86_ltr(TaskSelector);
  if (x86_str() != TaskSelector)
    failure = 1;
  x86_context32_t client = {.cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack32,
                            .ss = ClientStack32,
                            .eip = (unsigned long)client_entry,
                            .esp = (unsigned long)client_stack_top_offset,
                            .eflags = 2};
  x86_enter_cpl3_32(client);
}
