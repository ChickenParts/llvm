// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -fsyntax-only -verify %s

extern unsigned char stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(stack_top, 32, 40)]]
void x64_entry(void *state);
// expected-error@-2 {{x86 owned interrupt entry requires a freestanding i386 ELF target}}
