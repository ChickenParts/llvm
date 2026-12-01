// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <ia16intrin.h>

extern unsigned char __far_jump_stack_top[] __attribute__((aligned(2)));

_Static_assert(sizeof(ia16_far_jump_entry32_state_t) == 48,
               "bad IA16 far-jump state size");
_Static_assert(__builtin_offsetof(ia16_far_jump_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ss) == 40 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, cs) == 42 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, eflags) == 44,
               "bad IA16 far-jump state layout");

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void far_jump_entry(ia16_far_jump_entry32_state_ptr_t state);

typedef __typeof__(far_jump_entry) far_jump_entry_type;
far_jump_entry_type *far_jump_entry_pointer;
