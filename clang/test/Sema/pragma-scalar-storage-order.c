// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify=expected,le %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -fsyntax-only -verify=expected,be %s

// Malformed canonical pragmas diagnose cleanly and do not change the default.
#pragma scalar_storage_order // expected-warning {{expected identifier}}
#pragma scalar_storage_order invalid // expected-warning {{expected identifier}}
#pragma scalar_storage_order big-endian trailing // expected-warning {{extra tokens}}

#pragma scalar_storage_order big-endian
struct S1 { int i; };

#pragma scalar_storage_order little-endian
struct S2 { int i; };

#pragma scalar_storage_order default
struct S3 { int i; };

// Retain the historical prefixed spelling as a compatibility alias.
#pragma GCC scalar_storage_order big-endian
struct S4 { int i; };

#pragma GCC scalar_storage_order little-endian
struct S5 { int i; };

#pragma GCC scalar_storage_order invalid // expected-warning {{expected identifier}}
#pragma GCC scalar_storage_order default

// An explicit attribute overrides a current pragma default.
#pragma scalar_storage_order big-endian
struct __attribute__((scalar_storage_order("little-endian"))) S6 { int i; };
#pragma scalar_storage_order default

void f(struct S1 *s1, struct S2 *s2, struct S3 *s3,
       struct S4 *s4, struct S5 *s5, struct S6 *s6) {
  int *p1 = &s1->i; // le-error {{cannot take address of scalar with reverse storage order}}
  int *p2 = &s2->i; // be-error {{cannot take address of scalar with reverse storage order}}
  int *p3 = &s3->i;
  int *p4 = &s4->i; // le-error {{cannot take address of scalar with reverse storage order}}
  int *p5 = &s5->i; // be-error {{cannot take address of scalar with reverse storage order}}
  int *p6 = &s6->i; // be-error {{cannot take address of scalar with reverse storage order}}
  (void)p1;
  (void)p2;
  (void)p3;
  (void)p4;
  (void)p5;
  (void)p6;
}
