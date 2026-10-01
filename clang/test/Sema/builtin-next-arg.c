// RUN: %clang_cc1 -triple m68k-next-nextstep -fsyntax-only -verify %s

void variadic(int fixed, ...) {
  (void)__builtin_next_arg();
}

void fixed(int fixed) {
  (void)__builtin_next_arg(); // expected-error {{'__builtin_next_arg' used in function with fixed args}}
}

void too_many(int fixed, ...) {
  (void)__builtin_next_arg(1); // expected-error {{too many arguments to function call, expected 0, have 1}}
}
