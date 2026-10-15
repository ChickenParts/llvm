// RUN: %clang_cc1 -std=gnu11 -fgnu-incomplete-extern-arrays -fsyntax-only -verify %s

struct Incomplete; // expected-note 10 {{forward declaration of 'struct Incomplete'}}

typedef struct Incomplete TypedefArray[]; // expected-error {{array has incomplete element type}}
extern struct Incomplete nested_array[][2]; // expected-error {{array has incomplete element type}}
extern struct Incomplete (*pointer_to_array)[]; // expected-error {{array has incomplete element type}}
void array_parameter(struct Incomplete parameter[]); // expected-error {{array has incomplete element type}}
extern struct Incomplete bounded_array[1]; // expected-error {{array has incomplete element type}}

struct ContainsIncompleteArray {
  struct Incomplete flexible[]; // expected-error {{array has incomplete element type}}
};

struct Incomplete storage_array[]; // expected-error {{array has incomplete element type}}
extern struct Incomplete initialized_array[] = {{0}}; // expected-error {{array has incomplete element type}}

extern struct Incomplete layout_array[];
void incomplete_operations(void) {
  (void)sizeof(layout_array); // expected-error {{invalid application of 'sizeof' to an incomplete type}}
  (void)sizeof(layout_array[0]); // expected-error {{subscript of pointer to incomplete type 'struct Incomplete'}}
  (void)&layout_array[0]; // expected-error {{subscript of pointer to incomplete type 'struct Incomplete'}}
}
