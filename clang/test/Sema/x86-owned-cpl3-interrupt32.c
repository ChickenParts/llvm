// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <x86interruptintrin.h>

[[clang::x86_owned_cpl3_interrupt32(32, 40)]]
void user_gate(x86_owned_cpl3_interrupt32_state_t *state);

typedef __typeof__(user_gate) user_gate_type;
user_gate_type *user_gate_pointer;

void call_foreign_entry(x86_owned_cpl3_interrupt32_state_t *state) {
  user_gate(state); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

void call_foreign_entry_indirect(
    x86_owned_cpl3_interrupt32_state_t *state) {
  user_gate_pointer(state); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

[[clang::x86_owned_cpl3_interrupt32(0, 40)]] // expected-error {{x86 owned interrupt entry provider data selector must be a nonzero 16-bit ring-0 GDT selector constant}}
void null_selector(x86_owned_cpl3_interrupt32_state_t *state);

[[clang::x86_owned_cpl3_interrupt32(32, 41)]] // expected-error {{x86 owned interrupt entry provider extra data selector must be a nonzero 16-bit ring-0 GDT selector constant}}
void rpl_selector(x86_owned_cpl3_interrupt32_state_t *state);

[[clang::x86_owned_cpl3_interrupt32(32, 40)]] // expected-error {{x86 owned interrupt entry requires a void function with one pointer to a complete 64-byte register state}}
int wrong_return_type(x86_owned_cpl3_interrupt32_state_t *state);
