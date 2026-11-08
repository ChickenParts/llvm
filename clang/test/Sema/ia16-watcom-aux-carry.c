// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -verify %s
#pragma aux bad_bool value [cf] // expected-error {{carry result is not supported}}
unsigned bad_bool(void);
#pragma aux bad_signed value [ax cf] // expected-error {{carry result is not supported}}
long bad_signed(void);
#pragma aux bad_variadic value [cf] // expected-error {{carry result is not supported}}
_Bool bad_variadic(int, ...);
#pragma aux bad_unprototyped value [cf] // expected-error {{prototype required}}
_Bool bad_unprototyped();
#pragma aux escaped parm [ax] value [cf]
_Bool escaped(unsigned);
_Bool (*p)(unsigned) = escaped; // expected-error {{cannot take address}}
