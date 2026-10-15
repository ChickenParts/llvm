// RUN: %clang_cc1 -std=gnu11 -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -std=gnu11 -fno-gnu-incomplete-extern-arrays -fsyntax-only -verify=disabled %s

struct DisabledIncomplete; // disabled-note {{forward declaration of 'struct DisabledIncomplete'}}
extern struct DisabledIncomplete disabled_items[]; // disabled-error {{array has incomplete element type 'struct DisabledIncomplete'}}
