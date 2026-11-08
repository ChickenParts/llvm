// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -verify %s
#pragma aux duplicate parm [si] [si] // expected-error {{parm register set is not supported}}
int duplicate(int, int);
#pragma aux wrong parm [di] [cx] // expected-error {{parm arity}}
int wrong(int);
#pragma aux wide parm [si] // expected-error {{parm type}}
int wide(long);
#pragma aux pointer parm [di]
int pointer(int);
int (*p)(int) = pointer; // expected-error {{cannot take address}}
#pragma aux segment_scalar parm [es] // expected-error {{parm register set is not supported}}
int segment_scalar(int);
#pragma aux segment_integer parm [es di] // expected-error {{parm type is not supported}}
unsigned segment_integer(unsigned long);
#pragma aux segment_return value [es bx] // expected-error {{value register set is not supported}}
unsigned long segment_return(void);
#pragma aux grouped_count parm [cx dx] // expected-error {{parm arity is not supported}}
int grouped_count(int, int);
#pragma aux bad_word_result value [si] // expected-error {{value register is not supported}}
unsigned long bad_word_result(void);
