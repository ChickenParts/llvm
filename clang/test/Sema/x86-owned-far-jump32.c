// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <x86interruptintrin.h>

extern unsigned char far_jump_stack_top[] __attribute__((aligned(16)));

_Static_assert(sizeof(x86_owned_far_jump32_state_t) == 48,
               "bad i386 far-jump state size");
_Static_assert(__builtin_offsetof(x86_owned_far_jump32_state_t, eax) == 0 &&
                   __builtin_offsetof(x86_owned_far_jump32_state_t, esp) == 28 &&
                   __builtin_offsetof(x86_owned_far_jump32_state_t, ds) == 32 &&
                   __builtin_offsetof(x86_owned_far_jump32_state_t, ss) == 40 &&
                   __builtin_offsetof(x86_owned_far_jump32_state_t, cs) == 42 &&
                   __builtin_offsetof(x86_owned_far_jump32_state_t, eflags) == 44,
               "bad i386 far-jump state layout");

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
[[noreturn]] void far_jump_entry(x86_owned_far_jump32_state_t const *state);

typedef __typeof__(far_jump_entry) far_jump_entry_type;
far_jump_entry_type *far_jump_entry_pointer;
