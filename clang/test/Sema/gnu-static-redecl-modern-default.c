// RUN: not %clang_cc1 -std=gnu17 -fsyntax-only -verify %s

int modern_default_target(void); // expected-note {{previous declaration is here}}
static int modern_default_target(void) { return 1; } // expected-error {{static declaration of 'modern_default_target' follows non-static declaration}}
