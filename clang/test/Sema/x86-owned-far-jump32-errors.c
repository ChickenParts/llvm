// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <x86interruptintrin.h>

extern unsigned char far_jump_stack_top[] __attribute__((aligned(16)));
extern unsigned char unaligned_stack_top[];
extern unsigned long long wrong_width_stack_top[] __attribute__((aligned(16)));

struct wrong_state_layout {
  unsigned char bytes[48];
};

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
[[noreturn]] void far_jump_entry(x86_owned_far_jump32_state_t const *state);

void call_entry(x86_owned_far_jump32_state_t const *state) {
  far_jump_entry(state); // expected-error {{x86 owned far-jump entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(far_jump_entry) far_jump_entry_type;
far_jump_entry_type *far_jump_entry_pointer;
void call_entry_indirect(x86_owned_far_jump32_state_t const *state) {
  far_jump_entry_pointer(state); // expected-error {{x86 owned far-jump entry function cannot be called as an ordinary C function}}
}

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
void missing_noreturn(x86_owned_far_jump32_state_t const *state); // expected-error {{x86 owned far-jump entry cannot be variadic, an instance method, naked, always_inline, returns_twice, or another protected entry function}}

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
[[noreturn]] void returning_entry(x86_owned_far_jump32_state_t const *state) {
  (void)state;
  return; // expected-error {{x86 owned far-jump entry function cannot contain a return statement}}
}

[[clang::x86_owned_far_jump32(far_jump_stack_top, 0, 40)]] // expected-error {{x86 owned far-jump entry data selector must be a nonzero 16-bit ring-0 GDT selector constant}}
[[noreturn]] void null_data_selector(
    x86_owned_far_jump32_state_t const *state);

[[clang::x86_owned_far_jump32(far_jump_stack_top, 33, 40)]] // expected-error {{x86 owned far-jump entry data selector must be a nonzero 16-bit ring-0 GDT selector constant}}
[[noreturn]] void ring3_data_selector(
    x86_owned_far_jump32_state_t const *state);

[[clang::x86_owned_far_jump32(unaligned_stack_top, 32, 40)]] // expected-error {{x86 owned far-jump entry stack-top linker declaration must be 16-byte aligned}}
[[noreturn]] void unaligned_stack(
    x86_owned_far_jump32_state_t const *state);

[[clang::x86_owned_far_jump32(wrong_width_stack_top, 32, 40)]] // expected-error {{x86 owned far-jump entry stack-top declaration must describe an 8-bit object or a 32-bit word address}}
[[noreturn]] void wrong_width_stack(
    x86_owned_far_jump32_state_t const *state);

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
[[noreturn]] void wrong_state(struct wrong_state_layout const *state); // expected-error {{x86 owned far-jump entry requires a noreturn void function with one const pointer to a complete 48-byte state record}}
