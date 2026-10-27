// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fsyntax-only -verify %s
struct A { int x; }; struct B { int x; };
void takes(struct A *); // expected-note {{passing argument to parameter here}}
void check(struct B __attribute__((address_space(1))) *p) {
  takes(p); // expected-error {{changes address space of pointer}}
}
