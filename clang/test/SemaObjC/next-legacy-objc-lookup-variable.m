// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify %s
// expected-no-diagnostics

extern int objc_getClass;
int read_lookup_variable(void) { return objc_getClass; }
