// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fsyntax-only %s
// RUN: %clang_cc1 -triple=i386-pc-linux-gnu -fwatcom-compat -fsyntax-only %s

int cxx_linkage_function(int);
int cxx_linkage_function(int value) { return value; }
int __cdecl cxx_linkage_function(int);

extern "C" {
int c_linkage_function(int); // expected-note {{previous declaration is here}}
int call_c_linkage_function(int value) { return c_linkage_function(value); }
int __cdecl c_linkage_function(int value) { return value; } // expected-error {{function 'c_linkage_function' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}

// Establish the assembler name on the first declaration; the later calling
// convention change is still rejected independently of alias ordering.
int c_linkage_alias(int) __asm__("exact_c_linkage_alias"); // expected-note {{previous declaration is here}}
int call_c_linkage_alias(int value) { return c_linkage_alias(value); }
int __cdecl c_linkage_alias(int value) { return value; } // expected-error {{function 'c_linkage_alias' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
}
