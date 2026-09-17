// REQUIRES: x86-registered-target
// A #pragma aux naming an unknown function is an error at end of TU.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -verify %s

#pragma aux never_declared parm [bx] // expected-error {{#pragma aux 'never_declared' names an undeclared function}} \
// expected-note {{declare 'never_declared' before '#pragma aux' so the calling convention can be applied}}
int main(void) { return 0; }
