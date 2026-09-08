// RUN: %clang_cc1 -triple ia16-none-elf -fsyntax-only -verify %s

#define AS(N) __attribute__((address_space(N)))

typedef int function_type(int);

// Canonical program, near-code, and far-code spaces are valid on IA-16
// function types.
AS(1) function_type program_function;
AS(5) function_type explicit_near_function;
AS(6) function_type explicit_far_function;

// The historical __near/__far data-space spellings are canonicalized to code
// spaces only when they qualify a function type.
AS(2) function_type legacy_near_function;
AS(3) function_type legacy_far_function;
typedef int (__near *near_function_pointer)(int);
typedef int (__far *far_function_pointer)(int);

near_function_pointer get_near(void) {
  return &legacy_near_function;
}

far_function_pointer get_far(void) {
  return &legacy_far_function;
}

// Huge data and unrelated target address spaces remain invalid function
// qualifiers.
AS(4) function_type huge_data_function; // expected-error {{function type may not be qualified with an address space}}
AS(7) function_type unknown_function; // expected-error {{function type may not be qualified with an address space}}

// Object address spaces retain their ordinary meanings.
AS(2) int near_data;
AS(3) int far_data;
AS(4) int huge_data;
