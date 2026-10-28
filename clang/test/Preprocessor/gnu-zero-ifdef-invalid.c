// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -C -E -o /dev/null -verify %s
#ifdef 00 // expected-error {{macro name must be an identifier}}
#endif
#ifdef 0x0 // expected-error {{macro name must be an identifier}}
#endif
#ifdef 0L // expected-error {{macro name must be an identifier}}
#endif
#ifdef 1 // expected-error {{macro name must be an identifier}}
#endif
#ifdef "0" // expected-error {{macro name must be an identifier}}
#endif
#ifdef + // expected-error {{macro name must be an identifier}}
#endif
#ifdef // expected-error {{macro name missing}}
#endif
#ifdef 0 extra // expected-error {{macro name must be an identifier}}
#endif
#define 0 1 // expected-error {{macro name must be an identifier}}
#undef 0 // expected-error {{macro name must be an identifier}}
#if defined(0) // expected-error {{macro name must be an identifier}}
#endif
#if 0
#elifdef 0 // expected-warning {{use of a '#elifdef' directive is a C23 extension}} expected-error {{macro name must be an identifier}}
#endif
#if 0
#elifndef 0 // expected-warning {{use of a '#elifndef' directive is a C23 extension}} expected-error {{macro name must be an identifier}}
#endif
