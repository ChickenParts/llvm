// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fnext-pointer-target-qualifier-compat -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fno-gnu-static-redecl -fnext-pointer-target-qualifier-compat -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -std=gnu89 -pedantic -fgnu-static-redecl -fsyntax-only -verify=disabled -DSIMPLE_ONLY %s
// RUN: %clang_cc1 -std=gnu89 -pedantic-errors -fgnu-static-redecl -fsyntax-only -verify=disabled -DSIMPLE_ONLY %s

extern int values[2]; // disabled-note {{previous declaration is here}}
static int values[2] = {1, 2}; // disabled-error {{static declaration of 'values' follows non-static declaration}}
extern int tentative[2]; // disabled-note {{previous declaration is here}}
static int tentative[2]; // disabled-error {{static declaration of 'tentative' follows non-static declaration}}

#ifndef SIMPLE_ONLY
extern const char *cache[3]; // disabled-note {{previous declaration is here}}
static char *cache[3] = {0}; // disabled-error {{static declaration of 'cache' follows non-static declaration}}

extern int scalar; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static int scalar; // enabled-error {{static declaration of 'scalar' follows non-static declaration}} disabled-error {{static declaration of 'scalar' follows non-static declaration}}

int defined[2] = {1, 2}; // enabled-note {{previous definition is here}} disabled-note {{previous definition is here}}
static int defined[2]; // enabled-error {{static declaration of 'defined' follows non-static declaration}} disabled-error {{static declaration of 'defined' follows non-static declaration}}

extern int extern_defined[2] = {1, 2}; // enabled-warning {{'extern' variable has an initializer}} disabled-warning {{'extern' variable has an initializer}} enabled-note {{previous definition is here}} disabled-note {{previous definition is here}}
static int extern_defined[2]; // enabled-error {{static declaration of 'extern_defined' follows non-static declaration}} disabled-error {{static declaration of 'extern_defined' follows non-static declaration}}

extern int different_bounds[2]; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static int different_bounds[3]; // enabled-error {{redefinition of 'different_bounds' with a different type}} disabled-error {{redefinition of 'different_bounds' with a different type}}

extern int incomplete[]; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static int incomplete[2]; // enabled-error {{static declaration of 'incomplete' follows non-static declaration}} disabled-error {{static declaration of 'incomplete' follows non-static declaration}}

extern int different_type[2]; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static long different_type[2]; // enabled-error {{redefinition of 'different_type' with a different type}} disabled-error {{redefinition of 'different_type' with a different type}}

extern __thread int tls_array[2]; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
static __thread int tls_array[2]; // enabled-error {{static declaration of 'tls_array' follows non-static declaration}} disabled-error {{static declaration of 'tls_array' follows non-static declaration}}

extern int block_array[2];
void block_scope(void) {
  extern int block_array[2]; // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}}
  static int block_array[2]; // enabled-error {{static declaration of 'block_array' follows non-static declaration}} disabled-error {{static declaration of 'block_array' follows non-static declaration}}
}
#endif
