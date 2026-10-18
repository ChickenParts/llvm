// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -Wno-unused-value -fno-builtin -fsyntax-only -verify=default,common %s
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -Wno-unused-value -fno-builtin -fgnu-implicit-function-redeclarations -fno-gnu-implicit-function-redeclarations -fsyntax-only -verify=default,common %s
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -Wno-unused-value -fno-builtin -fgnu-implicit-function-redeclarations -fsyntax-only -verify=enabled,common %s
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -Wno-unused-value -fno-builtin -fgnu-implicit-function-redeclarations -fgnu-knr-calls -fsyntax-only -verify=enabled,common %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -Wno-unused-value -fno-builtin -fgnu-implicit-function-redeclarations -fsyntax-only -verify=enabled,common %s

typedef unsigned short u_short;
typedef unsigned short dev_t;

int file_scope_implicit_initializer = file_scope_implicit(); // common-error {{initializer element is not a compile-time constant}} common-note {{previous implicit declaration is here}}
char *file_scope_implicit(void); // common-error {{conflicting types for 'file_scope_implicit'}}

int checksum_call_before_declaration(void) {
  return checksum_16(1); // default-note {{previous implicit declaration is here}}
}

void checksum_declaration_in_another_function(void) {
  extern u_short checksum_16(void); // default-error {{conflicting types for 'checksum_16'}}
  (void)checksum_16();
}

void nested_block_implicit_then_external_declaration(void) {
  {
    nested_block_function(1); // default-note {{previous implicit declaration is here}}
  }
  extern unsigned short nested_block_function(unsigned short); // default-error {{conflicting types for 'nested_block_function'}}
}

int st_rw_call_before_definition(void) {
  return st_rw((short)1); // default-note {{previous implicit declaration is here}}
}

dev_t st_rw(value) // default-error {{conflicting types for 'st_rw'}}
dev_t value;
{
  return value;
}

int strcpy_call_before_declaration(void) {
  return strcpy("destination", "source") != 0; // default-note {{previous implicit declaration is here}}
}

void strcpy_declaration_in_another_function(void) {
  extern char *strcpy(char *, const char *); // default-error {{conflicting types for 'strcpy'}}
  (void)strcpy("destination", "source");
}

void same_scope_implicit_then_explicit(void) {
  same_scope_function(1); // common-note {{previous implicit declaration is here}}
  extern unsigned short same_scope_function(unsigned short); // common-error {{conflicting types for 'same_scope_function'}}
}

void explicit_declaration_in_first_scope(void) {
  extern int explicit_scope_function(int); // common-note {{previous declaration is here}}
}

void explicit_declaration_in_second_scope(void) {
  extern char *explicit_scope_function(void); // common-error {{conflicting types for 'explicit_scope_function'}}
}

int visible_prototype(int); // common-note {{previous declaration is here}}
char *visible_prototype(void) { // common-error {{conflicting types for 'visible_prototype'}}
  return 0;
}

void hidden_implicit_call_before_visible_prototype(void) {
  hidden_implicit_prototype();
}

int hidden_implicit_prototype(int); // common-note {{previous declaration is here}}
char *hidden_implicit_prototype(void) { // common-error {{conflicting types for 'hidden_implicit_prototype'}}
  return 0;
}

void hidden_implicit_call_before_block_redeclaration(void) {
  visible_block_prototype();
}

int visible_block_prototype(int); // common-note {{previous declaration is here}}
void block_redeclaration_keeps_visible_prototype(void) {
  extern char *visible_block_prototype(void); // common-error {{conflicting types for 'visible_block_prototype'}}
}

void implicit_before_nonvisible_explicit_a(void) {
  nonvisible_explicit_after_implicit(); // default-note {{previous implicit declaration is here}}
}

void implicit_before_nonvisible_explicit_b(void) {
  extern char *nonvisible_explicit_after_implicit(void); // default-error {{conflicting types for 'nonvisible_explicit_after_implicit'}} enabled-note {{previous declaration is here}}
}

int nonvisible_explicit_after_implicit(int); // enabled-error {{conflicting types for 'nonvisible_explicit_after_implicit'}}

void implicit_then_compatible_explicit_in_one_scope(void) {
  strict_chain_same_scope(1);
  extern int strict_chain_same_scope(int); // common-note {{previous declaration is here}}
  extern int strict_chain_same_scope(double); // common-error {{conflicting types for 'strict_chain_same_scope'}}
}

void implicit_then_compatible_explicit_in_another_scope(void) {
  explicit_chain_after_implicit(1);
  extern int explicit_chain_after_implicit(int); // enabled-note {{previous declaration is here}}
}

void different_scope_conflicts_with_explicit_chain(void) {
  extern int explicit_chain_after_implicit(double); // enabled-error {{conflicting types for 'explicit_chain_after_implicit'}}
}

void hidden_implicit_call_before_overloads(void) {
  explicit_overloads_after_implicit(); // default-note {{previous implicit declaration is here}}
}

int explicit_overloads_after_implicit(int) __attribute__((overloadable));
char *explicit_overloads_after_implicit(void) __attribute__((overloadable)); // default-error {{conflicting types for 'explicit_overloads_after_implicit'}}

void static_function_call_before_definition(void) {
  static_after_implicit(); // common-note {{previous implicit declaration is here}}
}

static int static_after_implicit(void) { // common-error {{static declaration of 'static_after_implicit' follows non-static declaration}}
  return 0;
}

void builtin_call_before_declaration(void) {
  __builtin_abs(1); // common-note {{'__builtin_abs' is a builtin with type 'int (int)'}}
}

void builtin_declaration_in_another_function(void) {
  extern double __builtin_abs(double); // common-error {{conflicting types for '__builtin_abs'}}
}
