// RUN: %clang_cc1 -x c++ -std=c++20 -Wno-unused-value -verify %s
// RUN: %clang_cc1 -x objective-c -std=c23 -Wno-unused-value -verify %s

[[clang::noderef]] int *leading; // expected-warning {{'clang::noderef' attribute ignored}}
int [[clang::noderef]] *type_position; // expected-warning {{'clang::noderef' attribute ignored}}
int * [[clang::noderef]] pointer_position; // expected-warning {{'clang::noderef' attribute ignored}}
int *trailing [[clang::noderef]]; // expected-warning {{'clang::noderef' attribute ignored}}

void test(void) {
  *leading; *type_position; *pointer_position; *trailing;
}
