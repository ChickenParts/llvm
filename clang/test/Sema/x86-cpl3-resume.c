// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i486 -std=c23 \
// RUN:   -ffreestanding -fsyntax-only -verify %s
#include <x86contextintrin.h>

void bad_alias(x86_context32_t context) {
  x86_resume_cpl3_16(context, 0x3b); // expected-error {{return stack alias selector must be a nonzero 16-bit ring-0 GDT selector constant}}
}

void zero_alias(x86_context32_t context) {
  x86_resume_cpl3_16(context, 0); // expected-error {{argument value 0 is outside the valid range}}
}

void dynamic_alias(x86_context32_t context, unsigned selector) {
  x86_resume_cpl3_16(context, selector); // expected-error {{must be a constant integer}}
}
