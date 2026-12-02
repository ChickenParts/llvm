// RUN: %clang_cc1 -triple i386-unknown-none-elf -ffreestanding -std=c23 \
// RUN:   -fsyntax-only -verify %s

[[clang::x86_far_return32]] void state_noop(void);
[[clang::x86_far_return32]] void state_noop(void) {}

void *state_noop_address = (void *)&state_noop;

void direct_call(void) {
  state_noop(); // expected-error {{x86 far-return function cannot be called as an ordinary C function}}
}

void indirect_call(void) {
  (&state_noop)(); // expected-error {{x86 far-return function cannot be called as an ordinary C function}}
}

void cast_call(void) {
  ((void (*)(void))&state_noop)(); // expected-error {{x86 far-return function cannot be called as an ordinary C function}}
}

[[clang::x86_far_return32]] int wrong_return(void); // expected-error {{x86 far-return function requires a void function with no parameters}}
[[clang::x86_far_return32]] void wrong_argument(int value); // expected-error {{x86 far-return function requires a void function with no parameters}}
[[clang::x86_far_return32]] void wrong_body(void) { // expected-error {{x86 far-return function must have an empty body}}
  ++* (volatile int *)0;
}
