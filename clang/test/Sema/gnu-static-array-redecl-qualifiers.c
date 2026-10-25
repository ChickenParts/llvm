// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fgnu-object-redecl-qualifiers -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fsyntax-only -verify=compatible %s
// compatible-no-diagnostics

extern const char *cache[3]; // expected-note {{previous declaration is here}}
static char *cache[3] = {0}; // expected-error {{redefinition of 'cache' with a different type}}
