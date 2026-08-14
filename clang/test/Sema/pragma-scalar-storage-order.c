// RUN: %clang_cc1 -fsyntax-only -verify %s

#pragma scalar_storage_order big-endian
struct S1 { int i; };

#pragma scalar_storage_order little-endian
struct S2 { int i; };

#pragma scalar_storage_order default
struct S3 { int i; };

// Retain the historical prefixed spelling as a compatibility alias.
#pragma GCC scalar_storage_order big-endian
struct S4 { int i; };

#pragma GCC scalar_storage_order invalid // expected-warning {{expected identifier in '#pragma GCC scalar_storage_order'}}

void f(struct S1 *s1, struct S2 *s2, struct S3 *s3, struct S4 *s4) {
  int *p1 = &s1->i; // expected-error {{cannot take address of scalar with reverse storage order}}
  int *p2 = &s2->i;
  int *p3 = &s3->i;
  int *p4 = &s4->i; // expected-error {{cannot take address of scalar with reverse storage order}}
}
