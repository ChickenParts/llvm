// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -fsyntax-only -verify %s
#include <x86interruptintrin.h>
extern unsigned char stack_top[] __attribute__((aligned(16)));
[[clang::x86_owned_interrupt32_table(stack_top, 32, 40)]] // expected-error {{x86 owned interrupt table requires}}
void bad_type(x86_owned_interrupt32_state_t *, int);
[[clang::x86_owned_interrupt32_table(stack_top, 32, 40)]] // expected-error {{x86 owned interrupt table requires}}
void wrong_count(x86_owned_interrupt32_state_t *);
[[clang::x86_owned_interrupt32_table(stack_top, 32, 40)]]
void table(x86_owned_interrupt32_state_t *, unsigned);
void ordinary(void) { table(0, 0); } // expected-error {{cannot be called as an ordinary C function}}
[[clang::x86_owned_interrupt32_table(stack_top, 32, 40)]]
void mismatch(x86_owned_interrupt32_state_t *, unsigned);
[[clang::x86_owned_interrupt32_table(stack_top, 32, 48)]]
void mismatch(x86_owned_interrupt32_state_t *, unsigned); // expected-error {{redeclaration does not match}}
