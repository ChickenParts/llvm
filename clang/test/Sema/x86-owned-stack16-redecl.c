// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -fsyntax-only -verify %s
#include <x86interruptintrin.h>
extern unsigned char stack_top[] __attribute__((aligned(16)));
[[clang::x86_owned_interrupt32_stack16(stack_top, 32, 40)]]
void int_gate(x86_owned_interrupt32_state_t *);
[[clang::x86_owned_interrupt32(stack_top, 32, 40)]]
void int_gate(x86_owned_interrupt32_state_t *); // expected-error {{redeclaration does not match}}
[[clang::x86_owned_exception32_stack16(stack_top, 32, 40)]]
void fault_gate(x86_owned_exception32_state_t *, unsigned);
[[clang::x86_owned_exception32(stack_top, 32, 40)]]
void fault_gate(x86_owned_exception32_state_t *, unsigned); // expected-error {{redeclaration does not match}}
