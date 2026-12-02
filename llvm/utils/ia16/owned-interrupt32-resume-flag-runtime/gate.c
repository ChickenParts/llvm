// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

enum {
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  SEL_MONITOR_CODE = 8,
  SEL_MONITOR_DATA = 16,
  SEL_MONITOR_ES = 24,
  SEL_MONITOR_SS = 32,
  SEL_PROVIDER_DATA = 72,
  SEL_PROVIDER_SS = 80,
  CLIENT_STACK_ALIAS_DELTA = 0x1000,
  CLIENT_STACK_SIZE = 1024,
  PROVIDER_STACK_SIZE = 2048,
  PROVIDER_STACK_TOP_SLACK = 16,
  PROVIDER_STACK_MARK = 0x71c34a9d,
  PROVIDER_ENTRY_COUNT = 7,
  EXPECTED_EXECUTE_BREAKS = 2
};

_Static_assert(sizeof(x86_owned_interrupt32_state_t) == 64,
               "owned interrupt state must be 64 bytes");
_Static_assert(__builtin_offsetof(x86_owned_interrupt32_state_t, eflags) == 60,
               "owned interrupt EFLAGS offset changed");

extern volatile unsigned char client_stack[];
extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char provider_stack_top[] __attribute__((aligned(16)));
extern unsigned char debug_target[];
extern volatile unsigned watched_value;

unsigned char provider_stack[PROVIDER_STACK_SIZE] __attribute__((aligned(16)));
volatile unsigned provider_cookie = 0x388c0dec;
volatile unsigned provider_hits;
volatile unsigned provider_bad;
volatile unsigned provider_int31_calls;
volatile unsigned provider_int32_calls;
volatile unsigned provider_preserve_calls;
volatile unsigned provider_debug_calls;
volatile unsigned provider_execute_breaks;
volatile unsigned provider_data_breaks;
volatile unsigned provider_rf_int_incoming;
volatile unsigned provider_plain_int_incoming;
volatile unsigned provider_preserve_incoming;
volatile unsigned provider_execute_incoming_rf[4];
volatile unsigned provider_data_incoming_rf;
volatile unsigned provider_stack_offsets[PROVIDER_ENTRY_COUNT];
volatile unsigned provider_stack_values[PROVIDER_ENTRY_COUNT];
volatile unsigned provider_live_flags[PROVIDER_ENTRY_COUNT];

unsigned int __readdr(unsigned int);
void __writedr(unsigned int, unsigned int);

[[gnu::noinline]] void provider_probe(void) {
  unsigned index = provider_hits;
  volatile unsigned stack_probes[PROVIDER_ENTRY_COUNT];
  if (index >= PROVIDER_ENTRY_COUNT) {
    provider_bad++;
    return;
  }
  stack_probes[index] = PROVIDER_STACK_MARK ^ index;
  unsigned offset = (unsigned)&stack_probes[index];
  unsigned flags = __builtin_ia32_readeflags_u32();
  provider_stack_offsets[index] = offset;
  provider_stack_values[index] = stack_probes[index];
  provider_live_flags[index] = flags;
  provider_hits = index + 1;

  if (offset < (unsigned)provider_stack + 64 ||
      offset >= (unsigned)provider_stack + PROVIDER_STACK_SIZE -
                    PROVIDER_STACK_TOP_SLACK ||
      (flags & 0x600u) != 0)
    provider_bad++;
}

static unsigned state_is_client(const x86_owned_interrupt32_state_t *state) {
  unsigned stack_begin = (unsigned)client_stack - CLIENT_STACK_ALIAS_DELTA;
  unsigned stack_end = stack_begin + CLIENT_STACK_SIZE;
  return state->cs == SEL_CLIENT_CODE && state->ds == SEL_CLIENT_DATA &&
         state->es == SEL_CLIENT_DATA && state->ss == SEL_CLIENT_SS &&
         state->fs == SEL_CLIENT_DATA && state->gs == SEL_CLIENT_SS &&
         state->eip >= 0x10000u && state->eip < 0x12000u &&
         state->esp >= stack_begin + 52 && state->esp < stack_end - 16 &&
         (state->eflags & 2u) != 0 && (state->eflags & 0x200u) == 0;
}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                                SEL_PROVIDER_SS)]]
void owned_int31(x86_owned_interrupt32_state_t *state) {
  provider_int31_calls++;
  provider_probe();
  if (!state_is_client(state) || (state->eflags & 0x10000u))
    provider_bad++;
  provider_rf_int_incoming = state->eflags & 0x10000u;
  state->eflags |= 0x10000u;
}

[[clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_int32(x86_owned_interrupt32_state_t *state) {
  provider_int32_calls++;
  provider_probe();
  if (!state_is_client(state) || (state->eflags & 0x10000u))
    provider_bad++;
  provider_plain_int_incoming = state->eflags & 0x10000u;
  /* The unmarked entry must ignore this staged request. */
  state->eflags |= 0x10000u;
}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                                SEL_PROVIDER_SS)]]
void owned_rf_preserve(x86_owned_interrupt32_state_t *state) {
  provider_preserve_calls++;
  provider_probe();
  if (!state_is_client(state))
    provider_bad++;
#ifndef OWNED388_HARDWARE_ONLY
  if (!(state->eflags & 0x10000u))
    provider_bad++;
#endif
  provider_preserve_incoming = state->eflags & 0x10000u;
  /* GDB seeded RF in the incoming hardware frame. The compiler must preserve
   * that frame bit even when the handler clears it in the staged state. */
  state->eflags &= ~0x10000u;
}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                                SEL_PROVIDER_SS)]]
void owned_debug(x86_owned_interrupt32_state_t *state) {
  unsigned dr6 = __readdr(6);
  unsigned visit = provider_debug_calls++;
  provider_probe();
  if (!state_is_client(state))
    provider_bad++;

  if (state->eip == (unsigned)&debug_target) {
    if (visit >= EXPECTED_EXECUTE_BREAKS) {
      provider_bad++;
      __writedr(7, 0);
    } else {
      provider_execute_incoming_rf[visit] = state->eflags & 0x10000u;
      provider_execute_breaks++;
      state->eflags |= 0x10000u;
    }
  } else if ((dr6 & 1u) != 0) {
    provider_data_incoming_rf = state->eflags & 0x10000u;
    provider_data_breaks++;
  } else {
    provider_bad++;
    __writedr(7, 0);
  }

  __writedr(6, 0xffff0ff0u);
}

[[clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_int21(x86_owned_interrupt32_state_t *state) {
  unsigned valid = state_is_client(state) &&
                   (state->eax & 0xffffu) == 0x4c01u &&
                   provider_int31_calls == 1 && provider_int32_calls == 1 &&
                   provider_preserve_calls == 1 &&
                   provider_execute_breaks == EXPECTED_EXECUTE_BREAKS &&
                   provider_data_breaks == 1 && provider_bad == 0;
  provider_probe();
  if (!valid)
    provider_bad++;

  __builtin_x86_context_transfer32(
      0, 0, 0, 0, 0, 0, 0, SEL_MONITOR_DATA, SEL_MONITOR_ES,
      SEL_MONITOR_DATA, SEL_MONITOR_ES,
      (unsigned long)monitor_resume_offset, SEL_MONITOR_CODE, 2,
      (unsigned long)monitor_stack_top, SEL_MONITOR_SS);
}
