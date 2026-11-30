// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <ia16intrin.h>

extern unsigned char __far_entry_stack_top[] __attribute__((aligned(2)));

_Static_assert(sizeof(ia16_far_entry32_state_t) == 52,
               "bad IA16 foreign far-entry state size");
_Static_assert(__builtin_offsetof(ia16_far_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ss) == 40 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, return_ip) == 46 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, flags) == 50,
               "bad IA16 foreign far-entry state layout");

[[clang::ia16_far_entry32(__far_entry_stack_top)]]
void foreign_entry(ia16_far_entry32_state_ptr_t state) {
  (void)state;
  return;
}

typedef __typeof__(foreign_entry) foreign_entry_function_t;
foreign_entry_function_t *foreign_entry_pointer;
