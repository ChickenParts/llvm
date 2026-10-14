// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -Wno-implicit-function-declaration -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -Wno-implicit-function-declaration -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-static-redecl -Wno-implicit-function-declaration -fsyntax-only -verify=enabled %s

int explicit_target(void); // disabled-note {{previous declaration is here}}
int (*address_before_definition)(void) = explicit_target;
int call_before_definition(void) { return explicit_target(); }
static int explicit_target(void) { return 7; } // disabled-error {{static declaration of 'explicit_target' follows non-static declaration}}

int call_implicit_target(void) {
  return implicit_target(); // disabled-note {{previous implicit declaration is here}}
}
static int implicit_target(void) { return 9; } // disabled-error {{static declaration of 'implicit_target' follows non-static declaration}}

extern int object_with_external_linkage; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static int object_with_external_linkage; // enabled-error {{static declaration of 'object_with_external_linkage' follows non-static declaration}} disabled-error {{static declaration of 'object_with_external_linkage' follows non-static declaration}}

int function_defined_externally(void) { return 1; } // enabled-note {{previous definition is here}} disabled-note {{previous definition is here}}
static int function_defined_externally(void) { return 2; } // enabled-error {{static declaration of 'function_defined_externally' follows non-static declaration}} disabled-error {{static declaration of 'function_defined_externally' follows non-static declaration}}

int declaration_only_target(void); // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static int declaration_only_target(void); // enabled-error {{static declaration of 'declaration_only_target' follows non-static declaration}} disabled-error {{static declaration of 'declaration_only_target' follows non-static declaration}}
