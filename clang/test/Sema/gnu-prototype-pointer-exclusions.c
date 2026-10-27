// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Wno-deprecated-non-prototype -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fgnu-knr-calls -Wno-deprecated-non-prototype -fsyntax-only -verify %s
struct A { int x; }; struct B { int x; };
void takes(struct A *); // expected-note 2 {{passing argument to parameter here}}
void funcptr(void (*p)(int)); // expected-note {{passing argument to parameter 'p' here}}
void old();
void count(struct A *, int); // expected-note {{'count' declared here}}
void agg(int); // expected-note {{passing argument to parameter here}}
struct A *ret(struct B *b) { return b; } // expected-error {{incompatible pointer types returning}}
void check(struct B *b, const struct B *cb, struct B **bb, void (*f)(long), struct B value) {
 struct A *a = b; // expected-error {{incompatible pointer types initializing}}
 a = b; // expected-error {{incompatible pointer types assigning}}
 takes(cb); // expected-error {{incompatible pointer types passing}}
 takes(bb); // expected-error {{incompatible pointer types passing}}
 funcptr(f); // expected-error {{incompatible function pointer types passing}}
 count(b); // expected-error {{too few arguments}}
 agg(value); // expected-error {{passing 'struct B' to parameter of incompatible type 'int'}}
 old(b);
}
