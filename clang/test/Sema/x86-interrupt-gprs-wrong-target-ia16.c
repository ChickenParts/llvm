// RUN: %clang_cc1 -triple ia16-unknown-none-elf -std=c2x -fsyntax-only -verify %s

[[clang::x86_interrupt_gprs]]
void handler(void); // expected-error {{'x86_interrupt_gprs' requires a 32-bit x86 target}}
