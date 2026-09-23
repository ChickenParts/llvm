// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -fsyntax-only -verify %s

// An explicit WatCall declaration is retained by a later default-spelled
// redeclaration.
int __watcall watcall_first(int);
int watcall_first(int);
int watcall_first(int value) { return value; }

// A prior default declaration cannot be silently changed to WatCall.
int plain_first(int); // expected-note{{previous declaration is here}}
int __watcall plain_first(int); // expected-error{{function declared 'watcall' here was previously declared without calling convention}}
