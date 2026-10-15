// RUN: %clang_cc1 -std=gnu89 -fgnu-block-scope-static-function-decl -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-block-scope-static-function-decl -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -std=gnu89 -pedantic -fgnu-block-scope-static-function-decl -fsyntax-only -verify=pedantic %s
// RUN: %clang_cc1 -std=gnu89 -pedantic-errors -fgnu-block-scope-static-function-decl -fsyntax-only -verify=pedantic %s

static void prior_static(void);
void calls_prior_static(int cond) {
  if (cond) {
    static void prior_static(void); // disabled-error {{function declared in block scope cannot have 'static' storage class}} pedantic-error {{function declared in block scope cannot have 'static' storage class}}
    prior_static();
  }
}
static void prior_static(void) {}

void block_scope_name_does_not_escape(void) {
  int block_scope_name = 0;
  {
    static void block_scope_name(void); // disabled-error {{function declared in block scope cannot have 'static' storage class}} pedantic-error {{function declared in block scope cannot have 'static' storage class}}
  }
  block_scope_name = 1;
  (void)block_scope_name;
}

extern int incompatible(int); // enabled-note {{previous declaration is here}} disabled-note {{previous declaration is here}} pedantic-note {{previous declaration is here}}
void incompatible_redeclaration(void) {
  static int incompatible(void); // enabled-error {{static declaration of 'incompatible' follows non-static declaration}} disabled-error {{function declared in block scope cannot have 'static' storage class}} disabled-error {{conflicting types for 'incompatible'}} pedantic-error {{function declared in block scope cannot have 'static' storage class}} pedantic-error {{conflicting types for 'incompatible'}}
}

void local_static_variable_is_unchanged(void) {
  static int local_variable;
  local_variable = 1;
}

void nested_function_definition_is_unchanged(void) {
  static void nested_function(void) {} // enabled-error {{function definition is not allowed here}} disabled-error {{function definition is not allowed here}} pedantic-error {{function definition is not allowed here}}
}
