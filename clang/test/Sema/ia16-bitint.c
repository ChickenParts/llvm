// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=medium -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=compact -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=large -std=c23 -fsyntax-only -verify %s

_BitInt(12) signed12;
unsigned _BitInt(12) unsigned12;
_BitInt(20) signed20;
unsigned _BitInt(20) unsigned20;
unsigned _BitInt(1) unsigned1;
unsigned _BitInt(128) unsigned128;
__int128 public_int128; // expected-error {{__int128 is not supported on this target}}
unsigned _BitInt(129) too_wide; // expected-error {{unsigned _BitInt of bit sizes greater than 128 not supported}}

_Static_assert(sizeof(signed12) == 2, "_BitInt(12) uses two bytes");
_Static_assert(sizeof(signed20) == 4, "_BitInt(20) uses four bytes");
