// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -Werror=unknown-attributes -fsyntax-only -verify %s

#include <x86interruptintrin.h>

_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE == 7,
               "CPL3 vector table stride");
_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES == 256,
               "CPL3 vector table bound");

[[clang::x86_owned_cpl3_interrupt32_table(32, 40)]]
void table(x86_owned_cpl3_interrupt32_state_t *, unsigned int);

[[clang::x86_owned_cpl3_interrupt32_table(32, 40, 48)]]
void table_stack16(x86_owned_cpl3_interrupt32_state_t *, unsigned int);

[[clang::x86_owned_cpl3_interrupt32_table(32, 40)]] // expected-error {{x86 owned CPL3 interrupt table requires a void function with a pointer to a complete 64-byte register state and an unsigned int vector}}
void wrong_vector_type(x86_owned_cpl3_interrupt32_state_t *, int);

[[clang::x86_owned_cpl3_interrupt32_table(32, 40)]] // expected-error {{x86 owned CPL3 interrupt table requires a void function with a pointer to a complete 64-byte register state and an unsigned int vector}}
void wrong_state_type(int *, unsigned int);

[[clang::x86_owned_cpl3_interrupt32_table(32, 40, 49)]] // expected-error {{x86 owned interrupt entry return stack alias selector must be a nonzero 16-bit ring-0 GDT selector constant}}
void invalid_return_alias(x86_owned_cpl3_interrupt32_state_t *, unsigned int);

[[clang::x86_owned_cpl3_interrupt32_table(32, 40)]]
void mismatched_table(x86_owned_cpl3_interrupt32_state_t *, unsigned int);
[[clang::x86_owned_cpl3_interrupt32_table(32, 48)]] // expected-error {{x86 owned interrupt entry redeclaration does not match its previous entry declaration}}
void mismatched_table(x86_owned_cpl3_interrupt32_state_t *, unsigned int);

void ordinary_call(void) {
  table(0, 0); // expected-error {{cannot be called as an ordinary C function}}
}
