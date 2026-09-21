// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c11 -fwatcom-compat -verify -verify-ignore-unexpected=note %s

#pragma aux late_return parm [bx]
int late_return(int);
int before_return(void) { return late_return(3); }
#pragma aux late_return parm [bx] value [dx] // expected-error {{conflicts with the declared calling convention}}

#pragma aux late_modify parm [bx]
int late_modify(int);
int before_modify(void) { return late_modify(3); }
#pragma aux late_modify parm [bx] modify [si] // expected-error {{conflicts with the declared calling convention}}

#pragma aux defined parm [bx]
int defined(int a) { return a; }
#pragma aux defined parm [bx] value [dx] // expected-error {{conflicts with the declared calling convention}}

#pragma aux remove_return parm [bx] value [dx]
int remove_return(int);
#pragma aux remove_return parm [bx] // expected-error {{conflicts with the declared calling convention}}

#pragma aux remove_alias "old_alias" parm caller []
int remove_alias(int);
#pragma aux remove_alias parm caller [] // expected-error {{conflicts with the declared calling convention}}

#pragma aux late_alias parm caller []
int late_alias(int);
int before_alias(void) { return late_alias(1); }
#pragma aux late_alias "new_alias" parm caller [] // expected-error {{conflicts with the declared calling convention}}

#pragma aux pending parm [bx]
#pragma aux pending parm [bx] value [dx] // expected-error {{conflicts with the declared calling convention}}
int pending(int);

#pragma aux identical parm [bx] value [dx] modify [si]
#pragma aux identical parm [bx] value [dx] modify [si]
int identical(int);
int use_identical(void) { return identical(5); }
#pragma aux identical parm [bx] value [dx] modify [si]

// A matching explicit calling convention is not a previous pragma contract.
int __attribute__((watcall)) predeclared(int);
#pragma aux predeclared parm [bx]
int use_predeclared(void) { return predeclared(5); }

#pragma aux forward_noproto parm [bx] // expected-error {{requires a prototype}}
int forward_noproto();
int backward_noproto();
#pragma aux backward_noproto parm [bx] // expected-error {{requires a prototype}}
#pragma aux forward_narrow parm routine [] value [dx] // expected-error {{requires a prototype}}
unsigned char forward_narrow();
unsigned char backward_narrow();
#pragma aux backward_narrow parm routine [] value [dx] // expected-error {{requires a prototype}}

#pragma aux empty_modify parm routine [] modify [] // expected-error {{empty or exact modify set is not supported}}
void empty_modify(void);
#pragma aux exact_modify parm routine [] modify exact [] // expected-error {{empty or exact modify set is not supported}}
void exact_modify(void);
#pragma aux wide_group parm [ax dx bx cx] // expected-error {{parm register set is not supported}}
int wide_group(int, int, int, int);
