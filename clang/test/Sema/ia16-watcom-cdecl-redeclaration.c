// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -fsyntax-only -verify -DWATCOM_CDECL_BUILTIN_HEADERS %s
// RUN: %clang_cc1 -triple=ia16-pc-msdos -std=gnu89 -fwatcom-compat -fsyntax-only -verify -Wno-implicit-function-declaration -DWATCOM_CDECL_C89 %s
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fsyntax-only %s
// RUN: %clang_cc1 -triple=i386-pc-linux-gnu -fwatcom-compat -fsyntax-only %s

int cdecl_after_call(int); // expected-note {{previous declaration is here}}
int call_before_cdecl(int value) { return cdecl_after_call(value); }
int __cdecl cdecl_after_call(int value) { return value; } // expected-error {{function 'cdecl_after_call' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}

int cdecl_after_use(int); // expected-note {{previous declaration is here}}
int call_before_cdecl_declaration(int value) { return cdecl_after_use(value); }
int __cdecl cdecl_after_use(int); // expected-error {{function 'cdecl_after_use' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
int cdecl_after_use(int value) { return value; }

typedef int __cdecl CdeclFunction(int);
int cdecl_from_typedef(int); // expected-note {{previous declaration is here}}
CdeclFunction cdecl_from_typedef; // expected-error {{function 'cdecl_from_typedef' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}

// A declaration through a typedef carries the explicit convention too.
CdeclFunction typedef_cdecl_first;
int typedef_cdecl_first(int value) { return value; }

// A convention explicitly present on the first declaration is inherited by a
// later definition that omits the spelling.
int __cdecl explicit_cdecl_first(int);
int explicit_cdecl_first(int value) { return value; }

// Source type information on any earlier redeclaration preserves the
// explicit convention even when an intervening declaration omits it.
int __cdecl cdecl_history(int);
int cdecl_history(int);
int __cdecl cdecl_history(int);

// Static C functions have internal linkage but follow the same Watcom naming
// convention and redeclaration rule.
static int static_cdecl_after_call(int); // expected-note {{previous declaration is here}}
int call_static_before_cdecl(int value) {
  return static_cdecl_after_call(value);
}
static int __cdecl static_cdecl_after_call(int value) { // expected-error {{function 'static_cdecl_after_call' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
  return value;
}

#ifdef WATCOM_CDECL_BUILTIN_HEADERS
// Implicit builtin declarations are not written Watcom declarations. Headers
// may give the first written declaration an explicit calling convention.
int __cdecl abs(int);
void *__cdecl memcpy(void *, const void *, unsigned);
#else
int abs(int); // expected-note {{previous declaration is here}}
int call_abs_before_cdecl(int value) { return abs(value); }
int __cdecl abs(int); // expected-error {{function 'abs' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
#endif

#ifdef WATCOM_CDECL_C89
// A source-level implicit declaration created by a call is significant to
// Watcom's declaration-order rule, including when Clang recognizes the name
// as a builtin but leaves the call external.
int first_with_implicit_prototype(int value) {
  return c89_implicit_function(value); // expected-note {{previous declaration is here}}
}
int __cdecl c89_implicit_function(int value) { // expected-error {{function 'c89_implicit_function' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
  return value;
}

int first_with_implicit_builtin(void) {
  return strcmp("a", "b"); // expected-note {{previous declaration is here}}
}
int __cdecl strcmp(const char *left, const char *right) { // expected-error {{function 'strcmp' was first declared without an explicit calling convention and cannot later be redeclared as __cdecl under -fwatcom-compat}}
  return *left - *right;
}
#endif
