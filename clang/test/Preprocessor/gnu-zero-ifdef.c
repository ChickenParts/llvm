// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -E -frewrite-includes -o /dev/null -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -detailed-preprocessing-record -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -C -E -o /dev/null -verify=enabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-zero-ifdef -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -fno-gnu-zero-ifdef -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=c89 -fgnu-zero-ifdef -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu99 -fgnu-zero-ifdef -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -x assembler-with-cpp -std=gnu89 -fgnu-zero-ifdef -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -x objective-c++ -std=gnu++98 -fgnu-zero-ifdef -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -x c++ -std=gnu++98 -fgnu-zero-ifdef -fsyntax-only -verify=strict %s
// enabled-no-diagnostics

#ifdef 0 // strict-error {{macro name must be an identifier}}
#error wrong branch
#else
int ifdef_zero;
#endif
#ifndef /* comment */ 0 /* comment */ // strict-error {{macro name must be an identifier}}
int ifndef_zero;
#else // strict-error@+1 {{wrong branch}}
#error wrong branch
#endif
#if 0
#ifdef 0
#error skipped
#endif
#endif
#ifndef 0 // strict-error {{macro name must be an identifier}}
#ifdef 0 // strict-error {{macro name must be an identifier}}
#error nested wrong branch
#else
int nested_else;
#endif
#endif
#define ZERO 0
#ifdef ZERO
int identifier_not_expanded;
#else
#error identifier must remain defined
#endif
#ifndef ZERO
#error identifier must remain defined
#endif
