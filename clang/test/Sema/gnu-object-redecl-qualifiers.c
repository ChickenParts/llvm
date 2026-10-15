// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-object-redecl-qualifiers -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -pedantic -fgnu-object-redecl-qualifiers -fsyntax-only -verify=pedantic %s
// RUN: %clang_cc1 -std=gnu89 -pedantic-errors -fgnu-object-redecl-qualifiers -fsyntax-only -verify=pedantic %s

extern int readonly_object; // disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
const int readonly_object = 7; // disabled-error {{redefinition of 'readonly_object' with a different type}} pedantic-error {{redefinition of 'readonly_object' with a different type}} enabled-note {{variable 'readonly_object' declared const here}}
void write_readonly_object(void) {
  readonly_object = 9; // enabled-error {{cannot assign to variable 'readonly_object' with const-qualified type 'const int'}}
}

typedef struct StmProcs { int (*callback)(void); } StmProcs;
extern StmProcs ipcStmProcs; // disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
const StmProcs ipcStmProcs = { 0 }; // disabled-error {{redefinition of 'ipcStmProcs' with a different type}} pedantic-error {{redefinition of 'ipcStmProcs' with a different type}}

extern int tentative_object; // disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
const int tentative_object; // Tentative definitions follow the same rule. disabled-error {{redefinition of 'tentative_object' with a different type}} pedantic-error {{redefinition of 'tentative_object' with a different type}}

extern int incompatible_base; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
const long incompatible_base = 1; // enabled-error {{redefinition of 'incompatible_base' with a different type}} disabled-error {{redefinition of 'incompatible_base' with a different type}} pedantic-error {{redefinition of 'incompatible_base' with a different type}}

extern int *incompatible_pointee; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
const int *const incompatible_pointee = 0; // enabled-error {{redefinition of 'incompatible_pointee' with a different type}} disabled-error {{redefinition of 'incompatible_pointee' with a different type}} pedantic-error {{redefinition of 'incompatible_pointee' with a different type}}

extern int volatile_mismatch; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
volatile int volatile_mismatch = 0; // enabled-error {{redefinition of 'volatile_mismatch' with a different type}} disabled-error {{redefinition of 'volatile_mismatch' with a different type}} pedantic-error {{redefinition of 'volatile_mismatch' with a different type}}

extern const int linkage_conflict; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
static const int linkage_conflict = 1; // enabled-error {{static declaration of 'linkage_conflict' follows non-static declaration}} disabled-error {{static declaration of 'linkage_conflict' follows non-static declaration}} pedantic-error {{static declaration of 'linkage_conflict' follows non-static declaration}}
