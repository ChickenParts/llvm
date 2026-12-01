// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <x86interruptintrin.h>

extern unsigned char far_entry_stack_top[] __attribute__((aligned(16)));

_Static_assert(sizeof(x86_owned_far_entry32_state_t) == 60,
               "bad i386 far-entry state size");
_Static_assert(__builtin_offsetof(x86_owned_far_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, ebx) == 4 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, ecx) == 8 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, edx) == 12 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, esi) == 16 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, edi) == 20 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, ebp) == 24 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, es) == 34 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, fs) == 36 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, gs) == 38 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, ss) == 40 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, cs) == 42 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, eip) == 44 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, return_eip) == 48 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, return_cs) == 52 &&
                   __builtin_offsetof(x86_owned_far_entry32_state_t, eflags) == 56,
               "bad i386 far-entry state layout");

[[clang::x86_owned_far_entry32(far_entry_stack_top, 32, 40)]]
void protected_far_entry(x86_owned_far_entry32_state_t const *state) {
  (void)state->eax;
  (void)state->es;
  (void)state->edi;
  (void)state->esp;
  (void)state->return_eip;
  (void)state->eflags;
}

typedef __typeof__(protected_far_entry) protected_far_entry_type;
protected_far_entry_type *protected_far_entry_pointer;
