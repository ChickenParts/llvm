// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <ia16intrin.h>

extern unsigned char __stack_top[] __attribute__((aligned(2)));
extern unsigned char __other_stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_entry32(__stack_top)]]
void valid_entry(ia16_far_entry32_state_ptr_t state);

void direct_call(ia16_far_entry32_state_ptr_t state) {
  valid_entry(state); // expected-error {{IA16 foreign entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(valid_entry) foreign_entry_function_t;
foreign_entry_function_t *foreign_entry_pointer;
void indirect_call(ia16_far_entry32_state_ptr_t state) {
  foreign_entry_pointer(state); // expected-error {{IA16 foreign entry function cannot be called as an ordinary C function}}
}

[[clang::ia16_far_entry32(__stack_top)]]
int nonvoid_entry(ia16_far_entry32_state_ptr_t state); // expected-error {{requires a void function}}

[[clang::ia16_far_entry32(__stack_top)]]
void missing_state(void); // expected-error {{requires one const SS-qualified pointer to a complete 52-byte state record}}

[[clang::ia16_far_entry32(__stack_top)]]
void wrong_state_address_space(
    const ia16_far_entry32_state_t __attribute__((address_space(1))) *state);
// expected-error@-2 {{requires one const SS-qualified pointer to a complete 52-byte state record}}

[[clang::ia16_far_entry32(__stack_top)]]
void writable_state(
    ia16_far_entry32_state_t __attribute__((address_space(2))) *state);
// expected-error@-2 {{requires one const SS-qualified pointer to a complete 52-byte state record}}

[[clang::ia16_far_entry32(__stack_top)]]
void extra_state(ia16_far_entry32_state_ptr_t state,
                 ia16_far_entry32_state_ptr_t extra);
// expected-error@-2 {{requires one const SS-qualified pointer to a complete 52-byte state record}}

[[clang::ia16_far_entry32(__stack_top)]]
void variadic_state(ia16_far_entry32_state_ptr_t state, ...);
// expected-error@-1 {{cannot be variadic}}

[[clang::ia16_far_entry32(__stack_top)]] [[noreturn]]
void noreturn_entry(ia16_far_entry32_state_ptr_t state);
// expected-error@-1 {{cannot be variadic, an instance method, noreturn}}

[[clang::ia16_far_entry32(__stack_top)]] __attribute__((naked))
void naked_entry(ia16_far_entry32_state_ptr_t state);
// expected-error@-1 {{cannot be variadic, an instance method, noreturn, naked}}

[[clang::ia16_far_entry32(__stack_top)]] __attribute__((always_inline))
void always_inline_entry(ia16_far_entry32_state_ptr_t state);
// expected-error@-1 {{cannot be variadic, an instance method, noreturn, naked, always_inline}}

[[clang::ia16_far_entry32(__other_stack_top)]]
void valid_entry(ia16_far_entry32_state_ptr_t state);
// expected-error@-1 {{redeclaration has a different stack-top symbol}}

extern unsigned char __unaligned_stack_top[];
[[clang::ia16_far_entry32(__unaligned_stack_top)]]
void unaligned_stack_top(ia16_far_entry32_state_ptr_t state);
// expected-error@-2 {{stack-top linker declaration must be two-byte aligned}}

extern unsigned long __wide_stack_top;
[[clang::ia16_far_entry32(__wide_stack_top)]]
void wide_stack_top(ia16_far_entry32_state_ptr_t state);
// expected-error@-2 {{stack-top declaration must describe an 8-bit object or a 16-bit word address}}

static unsigned char __local_stack_top[] __attribute__((aligned(2)));
[[clang::ia16_far_entry32(__local_stack_top)]]
void local_stack_top(ia16_far_entry32_state_ptr_t state);
// expected-error@-2 {{stack-top operand must name an external linker declaration}}

[[clang::ia16_far_entry32(__stack_top)]] __attribute__((fastcall))
void fastcall_entry(ia16_far_entry32_state_ptr_t state);
// expected-error@-1 {{cannot use a non-C calling convention}}
