// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -Wimplicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fsyntax-only -verify %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -Wno-deprecated-non-prototype -Wimplicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fsyntax-only -verify %s

void call_before_declaration(void) {
  warned_implicit_function(1); // expected-warning {{implicit declaration of function 'warned_implicit_function'}}
}

void declaration_in_another_scope(void) {
  extern unsigned short warned_implicit_function(unsigned short);
  (void)warned_implicit_function(2);
}
