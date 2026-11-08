// REQUIRES: x86-registered-target
// Unsupported #pragma aux clauses must error, never silently vanish.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -verify %s

// '=' introduces an inline body, never an identifier alias: rejected.
#pragma aux eq_alias = my_impl parm [bx] // expected-error {{'#pragma aux' '=' inline definition is not supported}}
int eq_alias(unsigned short a);

// Bare name with no clause is rejected (no silent watcall default).
#pragma aux bare_name // expected-error {{'#pragma aux' bare #pragma aux is not supported}}
int bare_name(unsigned short a);

// Recognized-but-unlowered clauses error loudly.
#pragma aux bad_loadds parm [bx] loadds // expected-error {{'#pragma aux' clause 'loadds' is not supported}}
int bad_loadds(unsigned short a);

#pragma aux bad_frame parm [bx] frame // expected-error {{'#pragma aux' clause 'frame' is not supported}}
int bad_frame(unsigned short a);

#pragma aux bad_reverse parm [bx] reverse // expected-error {{'#pragma aux' clause 'reverse' is not supported}}
int bad_reverse(unsigned short a);

#pragma aux bad_unknown parm [bx] frobnicate // expected-error {{'#pragma aux' clause 'frobnicate' is not supported}}
int bad_unknown(unsigned short a);

// Duplicate registers cannot represent distinct scalar arguments.
#pragma aux bad_ax parm [ax] [ax] // expected-error {{'#pragma aux' parm register set is not supported}}
int bad_ax(unsigned short a);

#pragma aux bad_dx parm [ax] [bx] [cx] [dx] [si] [di] [ax] // expected-error {{'#pragma aux' parm register set is not supported}}
int bad_dx(unsigned short a);

// A two-word result cannot be used with a one-word C return type.
#pragma aux bad_value parm [bx] value [ax dx] // expected-error {{'#pragma aux' value register set is not supported}}
int bad_value(unsigned short a);

// Modify sets other than [si] have no call-site lowering here.
#pragma aux bad_modify parm [bx] modify [ax] // expected-error {{'#pragma aux' modify [ax] is not supported}}
int bad_modify(unsigned short a);
