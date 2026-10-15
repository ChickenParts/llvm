/*
RUN: %clang_cc1 -std=c++11 -fsyntax-only -verify=default %s
RUN: %clang_cc1 -std=c++11 -Wno-error=return-mismatch -fsyntax-only -verify=downgraded %s
*/

int foo() { return; } /* default-error {{non-void function 'foo' should return a value}} */
/* downgraded-warning@-1 {{non-void function 'foo' should return a value}} */
