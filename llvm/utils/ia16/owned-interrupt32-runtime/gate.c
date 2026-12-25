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
  SEL_PROVIDER_CODE_ALT = 88,
  SEL_CLIENT_FAR_ES = 112,
  CLIENT_STACK_ALIAS_DELTA = 0x1000,
  CLIENT_STACK_SIZE = 1024,
  PROVIDER_STACK_SIZE = 2048,
  PROVIDER_STACK_TOP_SLACK = 16,
  PROVIDER_STACK_MARK = 0x71c34a9d,
  PROVIDER_ENTRY_COUNT = 5,
  PROVIDER_INT31_COUNT = 4
};

_Static_assert(sizeof(x86_owned_interrupt32_state_t) == 64,
               "owned interrupt state must be 64 bytes");
_Static_assert(__builtin_offsetof(x86_owned_interrupt32_state_t, ss) == 0 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, gs) == 4 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, fs) == 8 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, es) == 12 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, ds) == 16 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, edi) == 20 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, esi) == 24 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, ebp) == 28 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, esp) == 32 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, ebx) == 36 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, edx) == 40 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, ecx) == 44 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, eax) == 48 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, eip) == 52 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, cs) == 56 &&
                   __builtin_offsetof(x86_owned_interrupt32_state_t, eflags) == 60,
               "owned interrupt state field order changed");

extern volatile unsigned char client_stack[];
extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char provider_stack_top[] __attribute__((aligned(16)));

unsigned char provider_stack[PROVIDER_STACK_SIZE] __attribute__((aligned(16)));
volatile unsigned provider_cookie = 0x374c0dec;
volatile unsigned provider_hits;
volatile unsigned provider_bad;
volatile unsigned provider_int31_calls;
volatile unsigned provider_live_flags[PROVIDER_ENTRY_COUNT];
volatile unsigned long provider_stack_offsets[PROVIDER_ENTRY_COUNT];
volatile unsigned long provider_stack_values[PROVIDER_ENTRY_COUNT];

#ifdef OWNED32_FAR_ENTRY
volatile unsigned provider_far_hits;
#ifdef OWNED32_FAR_ENTRY_CS_RELATIVE
static volatile unsigned provider_far_probe_hits;
[[gnu::noinline]] void provider_far_probe(void) {
  provider_far_probe_hits++;
}
[[clang::x86_owned_far_entry32_cs_relative(provider_stack_top, 8, 16)]]
#else
[[clang::x86_owned_far_entry32(provider_stack_top, SEL_PROVIDER_DATA,
                              SEL_PROVIDER_SS)]]
#endif

void provider_far_entry(x86_owned_far_entry32_state_t const *state) {
  unsigned visit = provider_far_hits++;
  unsigned expected_cs = 64;
  unsigned expected_es = SEL_CLIENT_SS;
#ifdef OWNED32_FAR_ENTRY_CS_RELATIVE
  expected_cs = (visit & 1u) ? SEL_PROVIDER_CODE_ALT : 64;
  expected_es = SEL_CLIENT_FAR_ES;
  provider_far_probe();
#endif
  unsigned expected_flags = (visit & 1u) ? 0x481u : 0x440u;
  if (visit < 2)
    expected_flags |= 0x200u;
  if (visit >= 4 || state->eax != 0xa8410000u + (visit & 1u) ||
      state->ebx != 0xb8521020u || state->ecx != 0xc8632030u ||
      state->edx != 0xd8743040u || state->esi != 0xe9854050u ||
      state->edi != 0x15018u || state->ebp != 0xf1965060u ||
      state->ds != SEL_CLIENT_DATA || state->fs != SEL_CLIENT_DATA ||
      state->gs != SEL_CLIENT_SS ||
      state->es != expected_es || state->ss != SEL_CLIENT_SS ||
      state->cs != expected_cs || state->return_cs != SEL_CLIENT_CODE ||
      state->return_eip < 0x10000u || state->esp < 0x11000u ||
      (state->eflags & 0xed5u) != expected_flags ||
      (__builtin_ia32_readeflags_u32() & 0x600u))
    provider_bad = 1;
}
#endif

/* The C body takes the address of a volatile local. The monitor later reads
 * that exact physical word through its real-mode DS to verify SS translation. */
[[gnu::noinline]] void provider_probe(void) {
  unsigned index = provider_hits;
  volatile unsigned stack_probes[PROVIDER_ENTRY_COUNT];
  if (index >= PROVIDER_ENTRY_COUNT) {
    provider_bad++;
    return;
  }
  stack_probes[index] = PROVIDER_STACK_MARK ^ index;
  unsigned long offset = (unsigned long)&stack_probes[index];
  unsigned flags = __builtin_ia32_readeflags_u32();

  provider_stack_offsets[index] = offset;
  provider_stack_values[index] = stack_probes[index];
  provider_live_flags[index] = flags;
  provider_hits = index + 1;

  if (offset < (unsigned long)provider_stack + 64 ||
      offset >= (unsigned long)provider_stack +
                    PROVIDER_STACK_SIZE - PROVIDER_STACK_TOP_SLACK ||
      (flags & 0x600u) != 0)
    provider_bad++;
}

static unsigned state_is_client(const x86_owned_interrupt32_state_t *state) {
  unsigned long stack_begin = (unsigned long)client_stack -
                             CLIENT_STACK_ALIAS_DELTA;
  unsigned long stack_end = stack_begin + CLIENT_STACK_SIZE;
  return state->cs == SEL_CLIENT_CODE && state->ds == SEL_CLIENT_DATA &&
         state->es == SEL_CLIENT_DATA && state->ss == SEL_CLIENT_SS &&
         state->fs == SEL_CLIENT_DATA && state->gs == SEL_CLIENT_SS &&
         state->eip >= 0x10000UL && state->eip < 0x12000UL &&
         state->esp >= stack_begin + 52 && state->esp < stack_end - 16 &&
         (state->eflags & 2u) != 0 && (state->eflags & 0x200u) == 0;
}

static void edit_untrusted_structural_fields(
    x86_owned_interrupt32_state_t *state) {
  volatile x86_owned_interrupt32_state_t *untrusted = state;
  untrusted->ss = 0xffffu;
  untrusted->gs = 0xfff7u;
  untrusted->fs = 0xffefu;
  untrusted->es = 0xffe7u;
  untrusted->ds = 0xffdfu;
  untrusted->esp = 0xdeadbeefu;
  untrusted->eip = 0xbad0c0deu;
  untrusted->cs = 0xffffu;
}

[[clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_int31(x86_owned_interrupt32_state_t *state) {
  unsigned call = provider_int31_calls++;
  unsigned error_case = state->eax & 1u;
  unsigned arithmetic = error_case ? 0x8d5u : 0x8d4u;
  unsigned valid = state_is_client(state) &&
                   (state->eflags & 0x8d5u) ==
                       (error_case ? 0x81u : 0x41u);

  provider_probe();
  if (!valid || call >= PROVIDER_INT31_COUNT)
    provider_bad++;

  state->eax ^= 0x01020304u;
  state->ebx ^= 0x11111111u;
  state->ecx ^= 0x22222222u;
  state->edx ^= 0x33333333u;
  state->esi ^= 0x44444444u;
  state->edi ^= 0x55555555u;
  state->ebp ^= 0x66666666u;
  volatile unsigned *saved_flags = &state->eflags;
  *saved_flags = (state->eflags & ~0x8d5u) | arithmetic;
  /* The ABI permits arithmetic-flag edits only. These volatile attempts must
   * not alter the saved IF/DF or any structural return state. */
  *saved_flags |= 0x600u;

  if (call == 0)
    edit_untrusted_structural_fields(state);
}

[[clang::x86_owned_interrupt32(provider_stack_top, SEL_PROVIDER_DATA,
                               SEL_PROVIDER_SS)]]
void owned_int21(x86_owned_interrupt32_state_t *state) {
  unsigned valid = state_is_client(state) && state->eax == 0x0a214c01u &&
                   state->ebx == 0x0b220002u &&
                   state->ecx == 0x0c230003u &&
                   state->edx == 0x0d240004u &&
                   state->esi == 0x0e250005u &&
                   state->edi == 0x0f260006u &&
                   state->ebp == 0x10270007u &&
                   (state->eflags & 0x600u) == 0;

  provider_probe();
  if (!valid || provider_int31_calls != PROVIDER_INT31_COUNT)
    provider_bad++;

  /* Leave the owned provider stack and return to its 16-bit DOS monitor. */
  __builtin_x86_context_transfer32(
      0, 0, 0, 0, 0, 0, 0, SEL_MONITOR_DATA, SEL_MONITOR_ES,
      SEL_MONITOR_DATA, SEL_MONITOR_ES,
      (unsigned long)monitor_resume_offset, SEL_MONITOR_CODE, 2,
      (unsigned long)monitor_stack_top, SEL_MONITOR_SS);
}
