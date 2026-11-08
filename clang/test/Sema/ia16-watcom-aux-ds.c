// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -std=c23 -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=medium -std=c23 -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=compact -std=c23 -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=large -std=c23 -fwatcom-compat -verify %s
extern unsigned short resident_segment[];
extern unsigned short other_segment[];

#pragma aux valid parm [ds si]
[[clang::ia16_loadds(resident_segment)]]
unsigned valid(unsigned char __far *p) { return p != 0; }

#pragma aux bare parm [ds si]
[[clang::ia16_loadds]]
unsigned bare(unsigned char __far *p) { return p != 0; }

unsigned later(unsigned char __far *p);
#pragma aux later parm [ds si]
[[clang::ia16_loadds(resident_segment)]]
unsigned later(unsigned char __far *p) { return p != 0; }

#pragma aux redecl parm [ds si]
[[clang::ia16_loadds(resident_segment)]] unsigned redecl(unsigned char __far *);
[[clang::ia16_loadds(other_segment)]] unsigned redecl(unsigned char __far *); // expected-error {{different segment}}

#pragma aux missing parm [ds si]
unsigned missing(unsigned char __far *p) { return p != 0; } // expected-error {{DS parameter definition is not supported}}

[[clang::ia16_loadds]] void unrelated(void); // expected-error {{requires an IA16 interrupt handler or saved-register far callback}}

#pragma aux scalar parm [ds si] // expected-error {{parm type is not supported}}
unsigned scalar(unsigned long);

typedef unsigned (__far *far_function)(void);
#pragma aux code_pointer parm [ds si] // expected-error {{parm type is not supported}}
unsigned code_pointer(far_function);

#pragma aux huge_pointer parm [ds si] // expected-error {{parm type is not supported}}
unsigned huge_pointer(unsigned char __huge *);

#pragma aux invalid_result value [ds bx] // expected-error {{value register set is not supported}}
unsigned long invalid_result(void);
