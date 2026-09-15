// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -fsyntax-only -verify %s

void word_input(unsigned short value) {
  __asm__ volatile("" : : "e"(value));
}
void byte_input(unsigned char value) {
  __asm__ volatile("" : : "e"(value)); // expected-error {{invalid input size for constraint 'e'}}
}
void wide_input(unsigned long value) {
  __asm__ volatile("" : : "e"(value)); // expected-error {{invalid input size for constraint 'e'}}
}
void byte_output(void) {
  unsigned char value;
  __asm__ volatile("" : "=e"(value)); // expected-error {{invalid output size for constraint '=e'}}
}
void wide_output(void) {
  unsigned long value;
  __asm__ volatile("" : "=e"(value)); // expected-error {{invalid output size for constraint '=e'}}
}
void clobber_conflict(unsigned short value) {
  __asm__ volatile("" : : "e"(value) : "es"); // expected-error {{asm-specifier for input or output variable conflicts with asm clobber list}}
}
