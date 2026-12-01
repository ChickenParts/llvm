// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small \
// RUN:   -std=c23 -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <ia16intrin.h>

extern unsigned char __far_entry_stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_entry32_transparent(__far_entry_stack_top)]]
void transparent_foreign_entry(ia16_far_entry32_state_ptr_t state) {
  (void)state->eax;
  (void)state->flags;
  return;
}

typedef __typeof__(transparent_foreign_entry) transparent_entry_type;
transparent_entry_type *transparent_entry_pointer;
