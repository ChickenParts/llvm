// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <x86interruptintrin.h>

extern unsigned char callback_stack_top[] __attribute__((aligned(16)));
extern unsigned char unaligned_stack_top[];

struct wrong_state {
  unsigned char bytes[60];
};

[[clang::x86_owned_far_entry32(callback_stack_top, 32, 40)]]
void protected_callback(x86_owned_far_entry32_state_t const *state);

void direct_call(x86_owned_far_entry32_state_t const *state) {
  protected_callback(state); // expected-error {{x86 owned far-entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(protected_callback) protected_callback_type;
protected_callback_type *protected_callback_pointer;
void indirect_call(x86_owned_far_entry32_state_t const *state) {
  protected_callback_pointer(state); // expected-error {{x86 owned far-entry function cannot be called as an ordinary C function}}
}

[[clang::x86_owned_far_entry32(callback_stack_top, 0, 40)]] // expected-error {{x86 owned far-entry data selector must be a non-null ring-0 selector constant}}
void null_data_selector(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32(callback_stack_top, 32, 41)]] // expected-error {{x86 owned far-entry stack selector must be a non-null ring-0 selector constant}}
void ring3_stack_selector(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32(unaligned_stack_top, 32, 40)]] // expected-error {{x86 owned far-entry stack-top linker declaration must be 16-byte aligned}}
void unaligned_stack(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32(callback_stack_top, 32, 40)]]
void wrong_state_type(struct wrong_state const *state); // expected-error {{x86 owned far-entry requires a returning void function with one const pointer to a complete 60-byte state record}}

[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 16)]]
void relative_callback(x86_owned_far_entry32_state_t const *state);
[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 16)]]
void relative_callback(x86_owned_far_entry32_state_t const *state);

void relative_call(x86_owned_far_entry32_state_t const *state) {
  relative_callback(state); // expected-error {{x86 owned far-entry function cannot be called as an ordinary C function}}
}

[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 9)]] // expected-error {{x86 owned far-entry stack selector must be a non-null ring-0 selector constant}}
void unaligned_offset(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 65536, 8)]] // expected-error {{x86 owned far-entry data selector must be a non-null ring-0 selector constant}}
void large_offset(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 8)]]
void shared_data_stack(x86_owned_far_entry32_state_t const *state);

[[clang::x86_owned_far_entry32(callback_stack_top, 8, 16)]]
void conflicting_spelling(x86_owned_far_entry32_state_t const *state);
[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 16)]]
void conflicting_spelling(x86_owned_far_entry32_state_t const *state); // expected-error {{x86 owned far-entry redeclaration does not match its previous entry declaration}}
