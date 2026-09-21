// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -fsyntax-only -verify -verify-ignore-unexpected=note %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -x c++ -fsyntax-only -verify -verify-ignore-unexpected=note %s

typedef int (__attribute__((watcall)) *Callback)(int);
#pragma aux bx_target parm [bx]
int bx_target(int);
Callback saved = bx_target; // expected-error {{cannot take address}}
Callback explicit_address = &bx_target; // expected-error {{cannot take address}}
int through(Callback, int);
int escape(void) { return through(bx_target, 7); } // expected-error {{cannot take address}}
int direct(void) { return bx_target(7); }

#pragma aux dx_target parm caller [] value [dx]
int dx_target(void);
int (*dx_address)(void) = dx_target; // expected-error {{cannot take address}}

#pragma aux si_target parm caller [] modify [si]
void si_target(void);
void (*si_address)(void) = &si_target; // expected-error {{cannot take address}}

// The standard stack convention remains representable by a function pointer.
#pragma aux stack_target parm caller []
int stack_target(int);
int (*stack_address)(int) = stack_target;
int indirect_standard(void) { return stack_address(9); }
