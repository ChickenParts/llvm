// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

// IA-16 data accesses have defined default/near, SS, far, and huge spaces.
typedef unsigned short __attribute__((address_space(0))) *default_data_ptr;
typedef unsigned short __attribute__((address_space(2))) *stack_data_ptr;
typedef unsigned short __attribute__((address_space(3))) *far_data_ptr;
typedef unsigned short __attribute__((address_space(4))) *huge_data_ptr;

// Program and explicit near/far code spaces are valid for function types.
void model_code(void) __attribute__((address_space(1)));
void near_code(void) __attribute__((address_space(5)));
void far_code(void) __attribute__((address_space(6)));

// Code-only spaces cannot be used to qualify object data.
// expected-error@+1 {{address space 1 is not supported for data}}
typedef unsigned short __attribute__((address_space(1))) *model_code_data_ptr;
// expected-error@+1 {{address space 5 is not supported for data}}
typedef unsigned short __attribute__((address_space(5))) *near_code_data_ptr;
// expected-error@+1 {{address space 6 is not supported for data}}
typedef unsigned short __attribute__((address_space(6))) *far_code_data_ptr;

// Unknown IA-16 data spaces must be rejected before code generation.
// expected-error@+1 {{address space 7 is not supported for data}}
typedef unsigned short __attribute__((address_space(7))) *unknown_7_ptr;
// expected-error@+1 {{address space 256 is not supported for data}}
typedef unsigned short __attribute__((address_space(256))) *unknown_256_ptr;
// expected-error@+1 {{address space 257 is not supported for data}}
typedef unsigned short __attribute__((address_space(257))) *unknown_257_ptr;
// expected-error@+1 {{address space 258 is not supported for data}}
typedef unsigned short __attribute__((address_space(258))) *unknown_258_ptr;
