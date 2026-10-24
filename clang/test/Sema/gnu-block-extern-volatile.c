// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -fsyntax-only -verify %s

// The accepted case is limited to a visible, declaration-only file-scope
// extern followed by a block-scope extern that adds only top-level volatile.
extern int block_object;
void block_volatile_access(void) {
  extern volatile int block_object;
  block_object = 1;
  (void)block_object;
}

// The declaration's qualifier must remain visible to pointer conversions.
extern int address_object;
int *discard_volatile_address(void) {
  extern volatile int address_object;
  return &address_object; // expected-warning {{returning 'volatile int *' from a function with result type 'int *' discards qualifiers}}
}
volatile int *keep_volatile_address(void) {
  extern volatile int address_object;
  return &address_object;
}

// A new block extern without a prior file-scope declaration is unchanged.
void block_only_extern(void) {
  extern volatile int block_only_object;
  (void)block_only_object;
}

// A block-local object that shadows the file declaration hides that
// declaration from the volatile exception.
extern int shadowed_object; // expected-note {{previous declaration is here}}
void shadowed_local_object(void) {
  int shadowed_object;
  {
    extern volatile int shadowed_object; // expected-error {{redeclaration of 'shadowed_object' with a different type}}
    (void)shadowed_object;
  }
}

// The exception is directional and accepts only volatile, not const.
extern volatile int reverse_object; // expected-note {{previous declaration is here}}
void reverse_qualifiers(void) {
  extern int reverse_object; // expected-error {{redeclaration of 'reverse_object' with a different type}}
}
extern int const_object; // expected-note {{previous declaration is here}}
void const_qualifier(void) {
  extern const int const_object; // expected-error {{redeclaration of 'const_object' with a different type}}
}
extern int cv_object; // expected-note {{previous declaration is here}}
void const_volatile_qualifiers(void) {
  extern const volatile int cv_object; // expected-error {{redeclaration of 'cv_object' with a different type}}
}

// A prior definition, including a tentative definition, is not eligible.
int initialized_object = 1; // expected-note {{previous definition is here}}
void after_initialized_definition(void) {
  extern volatile int initialized_object; // expected-error {{redeclaration of 'initialized_object' with a different type}}
}
int tentative_object; // expected-note {{previous definition is here}}
void after_tentative_definition(void) {
  extern volatile int tentative_object; // expected-error {{redeclaration of 'tentative_object' with a different type}}
}

// Removing top-level volatile must leave the exact old type. Nested and base
// type differences remain errors.
extern int *nested_pointer; // expected-note {{previous declaration is here}}
void nested_qualifier(void) {
  extern volatile int *nested_pointer; // expected-error {{redeclaration of 'nested_pointer' with a different type}}
}
extern int base_type_object; // expected-note {{previous declaration is here}}
void base_type_mismatch(void) {
  extern volatile long base_type_object; // expected-error {{redeclaration of 'base_type_object' with a different type}}
}
extern int address_space_object; // expected-note {{previous declaration is here}}
void address_space_qualifier(void) {
  extern volatile int __attribute__((address_space(1))) address_space_object; // expected-error {{redeclaration of 'address_space_object' with a different type}}
}

// Only the first block declaration may use the exception. A later
// incompatible declaration in that block must still be rejected.
extern int repeated_object;
void repeated_block_mismatch(void) {
  extern volatile int repeated_object; // expected-note {{previous declaration is here}}
  extern int repeated_object; // expected-error {{redeclaration of 'repeated_object' with a different type}}
}

// A same-block predecessor cannot borrow the file-scope declaration to
// activate the exception a second time.
extern int block_predecessor_object;
void block_predecessor_blocks_exception(void) {
  extern int block_predecessor_object; // expected-note {{previous declaration is here}}
  extern volatile int block_predecessor_object; // expected-error {{redeclaration of 'block_predecessor_object' with a different type}}
}

extern int repeated_volatile_object;
void repeated_compatible_block_declarations(void) {
  extern volatile int repeated_volatile_object;
  extern volatile int repeated_volatile_object;
}
