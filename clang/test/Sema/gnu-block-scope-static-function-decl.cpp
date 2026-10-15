// RUN: %clang_cc1 -std=c++98 -fsyntax-only -verify %s

void cxx_block_scope_static_function(void) {
  static void target(void); // expected-error {{function declared in block scope cannot have 'static' storage class}}
}
