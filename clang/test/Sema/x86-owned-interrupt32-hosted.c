// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -fsyntax-only \
// RUN:   -verify %s

extern unsigned char stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(stack_top, 32, 40)]]
void hosted_entry(void *state);
// expected-error@-2 {{x86 owned interrupt entry requires a freestanding i386 ELF target}}
