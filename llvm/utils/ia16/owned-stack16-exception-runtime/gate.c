// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

enum {
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  SEL_PROVIDER_DATA = 72,
  SEL_PROVIDER_SS = 80,
  SEL_ALT_CLIENT_SS = 112,
  CLIENT_STACK_SIZE = 1024,
  CLIENT_STACK_LOW = 0x1000,
  CLIENT_HELPER_ESP = CLIENT_STACK_LOW + 0x200,
  PROVIDER_STACK_SIZE = 2048,
  PROVIDER_STACK_TOP_SLACK = 16,
  PROVIDER_STACK_MARK = 0x75c31a9d,
  EXPECTED_PROVIDER_PROBES = 4,
  EXPECTED_EXCEPTION_ENTRIES = 3
};

extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char provider_stack_top[] __attribute__((aligned(16)));
extern unsigned char client_redirect_low[], client_ss_landing_low[];
extern unsigned char client_ss_transfer_low[];

unsigned char provider_gdt[15 * 8] __attribute__((aligned(8)));
unsigned char provider_ldt[8] __attribute__((aligned(8)));
unsigned char provider_stack[PROVIDER_STACK_SIZE]
    __attribute__((aligned(16)));
volatile unsigned provider_cookie = 0x375c0dec;
volatile unsigned provider_hits;
volatile unsigned provider_bad;
volatile unsigned provider_exception_hits;
volatile unsigned provider_exception_bad;
volatile unsigned provider_exception_codes[EXPECTED_EXCEPTION_ENTRIES];
volatile unsigned long provider_exception_eips[EXPECTED_EXCEPTION_ENTRIES];
volatile unsigned long provider_exception_return_eips[EXPECTED_EXCEPTION_ENTRIES];
volatile unsigned long provider_exception_esps[EXPECTED_EXCEPTION_ENTRIES];
volatile unsigned provider_exception_sses[EXPECTED_EXCEPTION_ENTRIES];
volatile unsigned provider_redirect_flags[2];
volatile unsigned long provider_stack_offsets[EXPECTED_PROVIDER_PROBES];
volatile unsigned long provider_stack_values[EXPECTED_PROVIDER_PROBES];

/* A volatile stack object proves the private stack's SS-relative address. */
[[gnu::noinline]] void provider_probe(void) {
  unsigned index = provider_hits;
  volatile unsigned stack_probes[EXPECTED_PROVIDER_PROBES];
  if (index >= EXPECTED_PROVIDER_PROBES) {
    provider_bad++;
    return;
  }
  stack_probes[index] = PROVIDER_STACK_MARK ^ index;
  unsigned long offset = (unsigned long)&stack_probes[index];
  provider_stack_offsets[index] = offset;
  provider_stack_values[index] = stack_probes[index];
  provider_hits = index + 1;

  if (offset < (unsigned long)provider_stack + 64 ||
      offset >= (unsigned long)provider_stack + PROVIDER_STACK_SIZE -
                    PROVIDER_STACK_TOP_SLACK)
    provider_bad++;
}

static unsigned record_exception(x86_owned_exception32_state_t *state,
                                 unsigned error_code, unsigned expected) {
  unsigned index = provider_exception_hits++;
  provider_probe();
  if (index >= EXPECTED_EXCEPTION_ENTRIES) {
    provider_exception_bad++;
    return index;
  }
  provider_exception_codes[index] = error_code;
  provider_exception_eips[index] = state->eip;
  provider_exception_esps[index] = state->esp;
  provider_exception_sses[index] = state->ss;

  if (error_code != expected || state->cs != SEL_CLIENT_CODE ||
      state->ds != (error_code == 0x70 ? SEL_CLIENT_SS : SEL_CLIENT_DATA) ||
      state->ss != SEL_CLIENT_SS ||
      state->fs != SEL_CLIENT_DATA || state->gs != SEL_CLIENT_SS ||
      (error_code == 0x70 ? state->es != SEL_ALT_CLIENT_SS
                          : state->es != SEL_CLIENT_DATA) ||
      state->eip < 0x10000 || state->eip >= 0x12000 ||
      (state->esp & 0xffffu) < CLIENT_STACK_LOW + 64 ||
      (state->esp & 0xffffu) >= CLIENT_STACK_LOW + CLIENT_STACK_SIZE ||
      (state->eflags & 2u) == 0 || (state->eflags & 0x200u) != 0)
    provider_exception_bad++;
  return index;
}

[[clang::x86_owned_exception32_stack16(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_gp(x86_owned_exception32_state_t *state, unsigned error_code) {
  unsigned expected = error_code == 0x60 ?
#ifdef OWNED_EXC_NEGATIVE
      0x61u
#else
      0x60u
#endif
      : error_code;
  unsigned index = record_exception(state, error_code, expected);

  /* Selector 60h names a deliberately malformed GDT entry. The descriptor's
   * base and limit already name provider_ldt; repair only its type/present. */
  if (error_code == 0x60)
    provider_gdt[12 * 8 + 5] = 0x82;
  else if (error_code == 0x68 && index == 1) {
    state->edi = 0x375c375c;
    provider_redirect_flags[0] = state->eflags;
    state->eflags ^= 1u;
    provider_redirect_flags[1] = state->eflags;
    state->eip = 0x10000UL + (unsigned long)client_redirect_low;
  } else
  {
    provider_exception_bad++;
    /* A repeated unexpected #GP must leave the faulting instruction so the
     * guest can report it and the monitor can reject the run cleanly. */
    state->eip = 0x10000UL + (unsigned long)client_ss_landing_low;
  }
  if (index < EXPECTED_EXCEPTION_ENTRIES)
    provider_exception_return_eips[index] = state->eip;
}

[[clang::x86_owned_exception32_stack16(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_ss(x86_owned_exception32_state_t *state, unsigned error_code) {
  unsigned index = record_exception(state, error_code, 0x70);
  if (error_code != 0x70 || state->ds != SEL_CLIENT_SS ||
      state->es != SEL_ALT_CLIENT_SS)
    provider_exception_bad++;

  /* GDB clears P after x86_context_transfer32 loads this selector into ES and
   * stops immediately before the compiler-generated MOV SS. */
  provider_gdt[14 * 8 + 5] = 0x93;
  if (index < EXPECTED_EXCEPTION_ENTRIES)
    provider_exception_return_eips[index] = state->eip;
}

[[clang::x86_owned_interrupt32_stack16(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_prepare_ss(x86_owned_interrupt32_state_t *state) {
  if (state->cs != SEL_CLIENT_CODE || state->ds != SEL_CLIENT_DATA ||
      state->ss != SEL_CLIENT_SS || state->eax != 0x375)
    provider_bad++;

  /* The target helper only stages the context transfer. Keep its current DS
   * and SS bases equal so the public transfer builtin reads its C record from
   * the intended stack, while the exception path still begins with distinct
   * client DS and SS selectors. */
  __builtin_x86_context_transfer32(
      0, 0, 0, 0, 0, 0, 0, SEL_CLIENT_SS, SEL_CLIENT_DATA, SEL_CLIENT_DATA,
      SEL_CLIENT_SS, 0x10000UL + (unsigned long)client_ss_transfer_low,
      SEL_CLIENT_CODE, 2, CLIENT_HELPER_ESP,
      SEL_CLIENT_SS);
}

[[clang::x86_owned_interrupt32_stack16(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_int21(x86_owned_interrupt32_state_t *state) {
  provider_probe();
  if (provider_hits != EXPECTED_PROVIDER_PROBES ||
      provider_exception_hits != EXPECTED_EXCEPTION_ENTRIES ||
      state->cs != SEL_CLIENT_CODE || state->ds != SEL_CLIENT_DATA ||
      state->ss != SEL_ALT_CLIENT_SS || (state->eax & 0xffffu) != 0x4c01u)
    provider_bad++;

  /* Leave the provider stack and return to the 16-bit DOS monitor. */
  __builtin_x86_context_transfer32(
      0, 0, 0, 0, 0, 0, 0, 16, 24, 16, 24,
      (unsigned long)monitor_resume_offset, 8, 2,
      (unsigned long)monitor_stack_top, 32);
}
