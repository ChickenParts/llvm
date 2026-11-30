// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <x86interruptintrin.h>

extern unsigned char exception_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void exception_gate(x86_owned_exception32_state_t *state,
                    unsigned int error_code);

void direct_call(x86_owned_exception32_state_t *state) {
  exception_gate(state, 0); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(exception_gate) exception_entry_type;
exception_entry_type *exception_entry_pointer;
void indirect_call(x86_owned_exception32_state_t *state) {
  exception_entry_pointer(state, 0); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

