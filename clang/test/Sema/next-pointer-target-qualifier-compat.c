// RUN: %clang_cc1 -std=gnu89 -verify=expected,default -fsyntax-only %s
// RUN: %clang_cc1 -std=gnu89 -fnext-pointer-target-qualifier-compat -verify=expected,compat -fsyntax-only %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fnext-pointer-target-qualifier-compat -verify=expected,compat -fsyntax-only %s
// RUN: %clang_cc1 -std=gnu89 -pedantic -fnext-pointer-target-qualifier-compat -verify=expected,default,pedantic -fsyntax-only %s

typedef struct { void (*proc)(); } NXRegOpsVector[]; // pedantic-warning {{a function declaration without a prototype is deprecated in all versions of C}}
extern void NXRegisterOps(const NXRegOpsVector); // default-note {{previous declaration is here}}
void NXRegisterOps(NXRegOpsVector r) { (void)r; } // default-error {{conflicting types for 'NXRegisterOps'}}

void const_target(const int *); // default-note {{previous declaration is here}}
void const_target(int *); // default-error {{conflicting types for 'const_target'}}

void volatile_target(volatile int *); // default-note {{previous declaration is here}}
void volatile_target(int *); // default-error {{conflicting types for 'volatile_target'}}

void nested_target(const int **); // default-note {{previous declaration is here}}
void nested_target(int **); // default-error {{conflicting types for 'nested_target'}}

void different_depth(int *); // expected-note {{previous declaration is here}}
void different_depth(int **); // expected-error {{conflicting types for 'different_depth'}}

struct FirstTag { int member; };
struct SecondTag { int member; };
void different_base(struct FirstTag *); // expected-note {{previous declaration is here}}
void different_base(struct SecondTag *); // expected-error {{conflicting types for 'different_base'}}

void take_mutable(int *); // expected-note {{passing argument to parameter here}}
void assignment_controls(const int *cp) {
  int *p;
  p = cp; // expected-warning {{assigning to 'int *' from 'const int *' discards qualifiers}}
  take_mutable(cp); // expected-warning {{passing 'const int *' to parameter of type 'int *' discards qualifiers}}
}

void take_deep_mutable(int **); // expected-note {{passing argument to parameter here}}
void nested_assignment_controls(const int **cpp) {
  int **p;
  p = cpp; // expected-warning {{assigning to 'int **' from 'const int **' discards qualifiers in nested pointer types}}
  take_deep_mutable(cpp); // expected-warning {{passing 'const int **' to parameter of type 'int **' discards qualifiers in nested pointer types}}
}

void read_only_control(const int *cp) {
  *cp = 1; // expected-error {{read-only variable is not assignable}}
}
