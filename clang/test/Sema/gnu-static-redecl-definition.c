// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fsyntax-only -verify %s
// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-static-redecl -fsyntax-only -verify %s

// An unqualified definition after a static prototype is accepted in both
// modes. The opt-in mode changes linkage, which is checked by CodeGen tests.
static int eligible(void);
int eligible(void) { return 1; }

// Explicit storage classes and non-function declarations are not eligible for
// the new linkage rule.
static int explicit_static(void);
static int explicit_static(void) { return 2; }

static int explicit_extern(void);
extern int explicit_extern(void) { return 3; }

static int object; // expected-note {{previous definition is here}}
int object = 4; // expected-error {{non-static declaration of 'object' follows static declaration}}

static int declaration_only(void);
int declaration_only(void);

// A type mismatch remains an error after a static prototype.
static int incompatible(void); // expected-note {{previous declaration is here}}
int incompatible(int value) { return value; } // expected-error {{conflicting types for 'incompatible'}}

// A previous definition is still a redefinition, not an eligible prototype.
static int already_defined(void) { return 5; } // expected-note {{previous definition is here}}
int already_defined(void) { return 6; } // expected-error {{redefinition of 'already_defined'}}
