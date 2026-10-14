// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fsyntax-only -verify %s

int incompatible_type(int); // expected-note {{previous declaration is here}}
static int incompatible_type(void) { return 0; } // expected-error {{conflicting types for 'incompatible_type'}}
