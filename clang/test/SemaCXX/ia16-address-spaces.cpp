// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c++20 -fsyntax-only -verify %s

template <unsigned AS>
using data_ptr = unsigned short __attribute__((address_space(AS))) *;

// expected-error@+1 {{address space 7 is not supported for data}}
data_ptr<7> unsupported_data_space;

template <unsigned AS>
using code_fn = void __attribute__((address_space(AS)))();

code_fn<5> *valid_near_code_function;
code_fn<6> *valid_far_code_function;
