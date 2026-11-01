// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify %s

void f(void) {
  int objc_getClass = 0;
  objc_getClass("Root"); // expected-error {{called object type 'int' is not a function or function pointer}}
}
