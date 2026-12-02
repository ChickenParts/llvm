// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 \
// RUN:   -ffreestanding -std=c23 \
// RUN:   -fsyntax-only -verify %s

[[clang::x86_far_handler32]] void handler(void);
[[clang::x86_far_handler32]] void handler(void) {
  volatile unsigned *frame = __builtin_frame_address(0);
  frame[6] &= ~0x100u;
}

[[clang::x86_far_handler32]] void inherited_handler(void);
void inherited_handler(void) {}

void *handler_address = (void *)&handler;

void direct_call(void) {
  handler(); // expected-error {{x86 far-return function cannot be called as an ordinary C function}}
}

void cast_call(void) {
  ((void (*)(void))&handler)(); // expected-error {{x86 far-return function cannot be called as an ordinary C function}}
}

[[clang::x86_far_handler32]] int wrong_return(void); // expected-error {{x86 far-handler function requires a void function with no parameters}}
[[clang::x86_far_handler32]] void wrong_argument(int value); // expected-error {{x86 far-handler function requires a void function with no parameters}}
[[clang::x86_far_handler32]] void wrong_variadic(int, ...); // expected-error {{x86 far-handler function requires a void function with no parameters}}
[[clang::x86_far_handler32]] __attribute__((regparm(3))) void wrong_regparm(void); // expected-error {{x86 far-handler function requires the default C calling convention}}

[[clang::x86_far_handler32, noreturn]] void wrong_noreturn(void); // expected-error {{x86 far-handler function cannot be variadic, an instance method, noreturn, naked, always_inline, returns_twice, or another entry function}}
[[clang::x86_far_handler32, gnu::naked]] void wrong_naked(void); // expected-error {{x86 far-handler function cannot be variadic, an instance method, noreturn, naked, always_inline, returns_twice, or another entry function}}
[[clang::x86_far_handler32, gnu::always_inline]] inline void wrong_inline(void); // expected-error {{x86 far-handler function cannot be variadic, an instance method, noreturn, naked, always_inline, returns_twice, or another entry function}}

[[clang::x86_far_handler32]] void wrong_asm(void) { // expected-error {{x86 far-handler function cannot contain inline assembly}}
  __asm__ volatile("retl");
}

void ordinary_target(void); // expected-note {{target function has calling convention cdecl}}
[[clang::x86_far_handler32]] void wrong_musttail(void) {
  [[clang::musttail]] return ordinary_target(); // expected-error {{incompatible calling convention}} expected-note {{tail call required by 'clang::musttail' attribute here}}
}

void invalid_ordinary_redeclaration(void);
[[clang::x86_far_handler32]] void invalid_ordinary_redeclaration(void); // expected-error {{x86 far-handler function redeclaration does not match its previous declaration}}

[[clang::x86_far_return32]] void mixed_contract(void);
[[clang::x86_far_handler32]] void mixed_contract(void); // expected-error {{x86 far-handler function redeclaration does not match its previous declaration}}

[[clang::x86_far_handler32]] void mixed_contract_reverse(void);
[[clang::x86_far_return32]] void mixed_contract_reverse(void); // expected-error {{x86 far-return function redeclaration does not match its previous declaration}}
