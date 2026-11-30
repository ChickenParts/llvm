// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Wno-incompatible-function-pointer-types -fsyntax-only -verify %s

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));
extern unsigned char unaligned_stack_top[];
extern unsigned char other_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void valid_entry(x86_owned_interrupt32_state_t *state);

void direct_call(x86_owned_interrupt32_state_t *state) {
  valid_entry(state); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(valid_entry) owned_entry_type;
owned_entry_type *owned_entry_pointer;
void indirect_call(x86_owned_interrupt32_state_t *state) {
  owned_entry_pointer(state); // expected-error {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

typedef void ordinary_entry_type(x86_owned_interrupt32_state_t *);
ordinary_entry_type *ordinary_entry_pointer;
void implicit_conversion(void) {
  ordinary_entry_pointer = valid_entry;
  // expected-error@-1 {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
  owned_entry_pointer = ordinary_entry_pointer;
  // expected-error@-1 {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

void cast_to_ordinary(void) {
  ordinary_entry_pointer = (ordinary_entry_type *)valid_entry;
  // expected-error@-1 {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

void cast_to_owned(void) {
  owned_entry_pointer = (owned_entry_type *)ordinary_entry_pointer;
  // expected-error@-1 {{x86 owned interrupt entry function cannot be called as an ordinary C function}}
}

[[clang::x86_owned_interrupt32(monitor_stack_top, 0, 40)]]
void null_data_selector(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry data selector must be a nonzero 16-bit ring-0 GDT selector constant}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 33, 40)]]
void ring3_data_selector(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry data selector must be a nonzero 16-bit ring-0 GDT selector constant}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 65536)]]
void wide_stack_selector(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry stack selector must be a nonzero 16-bit ring-0 GDT selector constant}}

[[clang::x86_owned_interrupt32(unaligned_stack_top, 32, 40)]]
void unaligned_entry_stack(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry stack-top linker declaration must be 16-byte aligned}}

static unsigned char local_stack_top[64] __attribute__((aligned(16)));
[[clang::x86_owned_interrupt32(local_stack_top, 32, 40)]]
void local_entry_stack(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry stack-top operand must name an external linker declaration}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
int nonvoid_entry(x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry requires a void function with one pointer to a complete 64-byte register state}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void missing_state(void);
// expected-error@-2 {{x86 owned interrupt entry requires a void function with one pointer to a complete 64-byte register state}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void variadic_entry(x86_owned_interrupt32_state_t *state, ...);
// expected-error@-2 {{x86 owned interrupt entry requires a void function with one pointer to a complete 64-byte register state}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
__attribute__((fastcall)) void fastcall_entry(
    x86_owned_interrupt32_state_t *state);
// expected-error@-3 {{x86 owned interrupt entry requires the default C calling convention without regparm}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
__attribute__((regparm(2))) void regparm_entry(
    x86_owned_interrupt32_state_t *state);
// expected-error@-3 {{x86 owned interrupt entry requires the default C calling convention without regparm}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
__attribute__((naked)) void naked_entry(
    x86_owned_interrupt32_state_t *state);
// expected-error@-2 {{x86 owned interrupt entry cannot be variadic, an instance method, noreturn, naked, always_inline, returns_twice, or another interrupt entry function}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40), gnu::interrupt]]
void mixed_interrupt_entry(x86_owned_interrupt32_state_t *state);
// expected-error@-1 {{x86 owned interrupt entry cannot be variadic, an instance method, noreturn, naked, always_inline, returns_twice, or another interrupt entry function}}

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void changed_stack_entry(x86_owned_interrupt32_state_t *state);
[[clang::x86_owned_interrupt32(other_stack_top, 32, 40)]]
void changed_stack_entry(x86_owned_interrupt32_state_t *state);
// expected-error@-1 {{x86 owned interrupt entry redeclaration does not match its previous entry declaration}}
