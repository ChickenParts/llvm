// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fsyntax-only -verify %s

// The first alternative is a general register.  A later Rah alternative must
// not make Sema report AH as the sole register: the named AL variable still
// conflicts with the AL clobber under the base X86 first-alternative rule.
void ia16_fixed_register_alternative(void) {
  register unsigned char value __asm__("al");
  __asm__ volatile("" : "=r,Rah"(value) : : "al"); // expected-error {{asm-specifier for input or output variable conflicts with asm clobber list}}
}

void ia16_fixed_register_alternative_first(void) {
  register unsigned char value __asm__("al");
  __asm__ volatile("" : "=Rah,r"(value) : : "ah");
}
