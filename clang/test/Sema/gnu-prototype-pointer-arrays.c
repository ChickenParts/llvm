// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fsyntax-only -verify %s
void target(int *(*p)[2]); // expected-note 2 {{passing argument to parameter 'p' here}}
void multi(int *(*p)[2][3]); // expected-note 2 {{passing argument to parameter 'p' here}}
void scalar_array(int (*p)[2]); // expected-note 2 {{passing argument to parameter 'p' here}}
void scalar(int *p); // expected-note {{passing argument to parameter 'p' here}}
void qualified(const float *(*p)[2], const float *(*m)[2][3]) {
  target(p); // expected-error {{incompatible pointer types passing}}
  multi(m); // expected-error {{incompatible pointer types passing}}
}
void address_space(float __attribute__((address_space(1))) *(*p)[2],
                   float __attribute__((address_space(1))) *(*m)[2][3]) {
  target(p); // expected-error {{incompatible pointer types passing}}
  multi(m); // expected-error {{incompatible pointer types passing}}
}
void arrays(float (*p)[2], float *s) {
  scalar_array(p); // expected-error {{incompatible pointer types passing}}
  scalar(p); // expected-error {{incompatible pointer types passing}}
  scalar_array(s); // expected-error {{incompatible pointer types passing}}
}
