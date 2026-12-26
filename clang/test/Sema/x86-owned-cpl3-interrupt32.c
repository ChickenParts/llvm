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

#include <x86contextintrin.h>

[[clang::x86_owned_cpl3_interrupt32_stack16(32, 40, 48)]]
void user_gate16(x86_owned_cpl3_interrupt32_state_t *state);
[[clang::x86_owned_cpl3_interrupt32_stack16(32, 40, 56)]]
void user_gate16(x86_owned_cpl3_interrupt32_state_t *state); // expected-error {{redeclaration does not match}}

[[clang::x86_owned_cpl3_interrupt32_stack16(32, 40, 49)]] // expected-error {{return stack alias selector must be a nonzero 16-bit ring-0 GDT selector constant}}
void wrong_alias(x86_owned_cpl3_interrupt32_state_t *);

void bad_launch(x86_context32_t *state) {
  x86_enter_cpl3_16(*state, 49); // expected-error {{return stack alias selector must be a nonzero 16-bit ring-0 GDT selector constant}}
}

[[clang::x86_owned_cpl3_exception32(32, 40)]]
void user_fault(x86_owned_cpl3_exception32_state_t *state, unsigned error);

void call_fault(x86_owned_cpl3_exception32_state_t *state) {
  user_fault(state, 0); // expected-error {{cannot be called as an ordinary C function}}
}

[[clang::x86_owned_cpl3_exception32(32, 40)]] // expected-error {{requires a void function}}
void signed_error(x86_owned_cpl3_exception32_state_t *state, int error);

[[clang::x86_owned_mixed_debug32(32, 40, 4)]] // expected-error {{requires integer constant between 0 and 3 inclusive}}
void bad_debug_mask(x86_owned_mixed_debug32_state_t *state);

[[clang::x86_owned_mixed_debug32(32, 40, 0)]]
void mixed_debug(x86_owned_mixed_debug32_state_t *state);
[[clang::x86_owned_mixed_debug32(32, 40, X86_OWNED_DEBUG32_SET_RF)]]
void mixed_debug(x86_owned_mixed_debug32_state_t *state); // expected-error {{redeclaration does not match}}

extern unsigned char v86_top[], different_top[];
[[clang::x86_owned_v86_shared32(32, 40, &v86_top)]]
void v86_shared(x86_owned_v86_shared32_state_t *, unsigned, unsigned);
[[clang::x86_owned_v86_shared32(32, 40, &different_top)]]
void v86_shared(x86_owned_v86_shared32_state_t *, unsigned, unsigned); // expected-error {{redeclaration does not match}}

[[clang::x86_owned_v86_shared32(32, 40, &v86_top)]] // expected-error {{requires a void function}}
void v86_wrong_signature(x86_owned_v86_shared32_state_t *, unsigned);

[[noreturn]] void other(unsigned, unsigned);
[[noreturn]] void different_other(unsigned, unsigned);
void returns(unsigned, unsigned);
[[noreturn]] void wrong_other(unsigned);

[[clang::x86_owned_v86_shared32(32, 40, &v86_top, other)]]
void v86_with_other(x86_owned_v86_shared32_state_t *, unsigned, unsigned);
[[clang::x86_owned_v86_shared32(32, 40, &v86_top, different_other)]]
void v86_with_other(x86_owned_v86_shared32_state_t *, unsigned, unsigned); // expected-error {{redeclaration does not match}}

[[clang::x86_owned_v86_shared32(32, 40, &v86_top, returns)]] // expected-error {{requires a named nonreturning C calling convention function}}
void v86_returns(x86_owned_v86_shared32_state_t *, unsigned, unsigned);
[[clang::x86_owned_v86_shared32(32, 40, &v86_top, wrong_other)]] // expected-error {{requires a named nonreturning C calling convention function}}
void v86_wrong_other(x86_owned_v86_shared32_state_t *, unsigned, unsigned);
