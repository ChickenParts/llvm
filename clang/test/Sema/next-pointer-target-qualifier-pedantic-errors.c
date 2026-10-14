// RUN: %clang_cc1 -std=gnu89 -pedantic-errors -fnext-pointer-target-qualifier-compat -verify -fsyntax-only %s

void f(const int *); // expected-note {{previous declaration is here}}
void f(int *); // expected-error {{conflicting types for 'f'}}
