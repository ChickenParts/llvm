// RUN: %clang_cc1 -fsyntax-only -verify %s

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int i;
  int arr[4];
};

void f(struct S *s) {
  int *p1 = &s->i; // expected-error {{cannot take address of scalar with reverse storage order}}
  int *p2 = &s->arr[1]; // expected-error {{cannot take address of scalar with reverse storage order}}
}

struct __attribute__((scalar_storage_order("invalid"))) S2 { // expected-warning {{'scalar_storage_order' attribute argument not supported: invalid}}
  int i;
};
