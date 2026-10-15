// RUN: %clang_cc1 -std=c++98 -fsyntax-only -verify %s

extern int cxx_object; // expected-note {{previous declaration is here}}
const int cxx_object = 1; // expected-error {{redefinition of 'cxx_object' with a different type}}
