// REQUIRES: x86-registered-target
// A #pragma aux that conflicts with an explicit calling convention errors.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -verify %s

#pragma aux conflicted parm [bx] // expected-error {{#pragma aux 'conflicted' conflicts with the declared calling convention}}
int __attribute__((stdcall)) conflicted(unsigned short a); // expected-note {{function 'conflicted' is already declared with a different calling convention}}
