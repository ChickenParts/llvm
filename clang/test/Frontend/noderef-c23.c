// RUN: %clang_cc1 -std=c23 -Wno-unused-value -verify %s

int test(int [[clang::noderef]] *p) { // expected-note 2 {{p declared here}}
  int *q = p; // expected-warning {{casting to dereferenceable pointer removes 'noderef' attribute}}
  q = (int *)p; // Explicit casts behave like the GNU spelling.
  return *p + p[3]; // expected-warning 2 {{dereferencing p; was declared with a 'noderef' type}}
}

#define AS [[clang::address_space(1)]]
#define ND [[clang::noderef]]
int combined(int AS ND *a, int ND AS *b, // expected-note {{a declared here}} expected-note {{b declared here}}
             int [[clang::address_space(1), clang::noderef]] *c) { // expected-note {{c declared here}}
  int AS *q = a; // expected-warning {{casting to dereferenceable pointer removes 'noderef' attribute}}
  q = b; // expected-warning {{casting to dereferenceable pointer removes 'noderef' attribute}}
  q = c; // expected-warning {{casting to dereferenceable pointer removes 'noderef' attribute}}
  return *a + b[1] + *c; // expected-warning {{dereferencing a; was declared with a 'noderef' type}} expected-warning {{dereferencing b; was declared with a 'noderef' type}} expected-warning {{dereferencing c; was declared with a 'noderef' type}}
}

int [[clang::noderef]] scalar; // expected-warning {{'noderef' can only be used on an array or pointer type}}
int [[clang::noderef]] array[3]; // expected-note {{array declared here}}
typedef int T;
T [[clang::noderef]] *typed; // expected-note {{typed declared here}}
int [[clang::noderef]] *first, *second; // expected-note {{first declared here}} expected-note {{second declared here}}
void placements(void) {
  array[1]; // expected-warning {{dereferencing array; was declared with a 'noderef' type}}
  *typed; // expected-warning {{dereferencing typed; was declared with a 'noderef' type}}
  *first; // expected-warning {{dereferencing first; was declared with a 'noderef' type}}
  *second; // expected-warning {{dereferencing second; was declared with a 'noderef' type}}
}
