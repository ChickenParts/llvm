// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -verify %s
#pragma aux allowed parm [bx] value [ax] modify exact []
unsigned allowed(unsigned);
#pragma aux defined parm [bx] value [ax] modify exact [ax]
unsigned defined(unsigned x) { return x + 1; }
#pragma aux identity parm [ax] value [ax] modify exact []
unsigned identity(unsigned x) { return x; }
#pragma aux duplicate parm [bx] modify exact [ax ax] // expected-error {{exact modify set is not supported}}
void duplicate(unsigned);
#pragma aux bad_segment parm [bx] modify exact [ds] // expected-error {{modify register 'ds' is not supported}}
void bad_segment(unsigned);
