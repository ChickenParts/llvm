// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c++20 -fsyntax-only -verify %s

template <unsigned AS>
// expected-error@+1 {{address space 256 is not supported for data}}
using data_ptr = unsigned short __attribute__((address_space(AS))) *;

data_ptr<7> cs_data_space;
// expected-note@+1 {{in instantiation of template type alias 'data_ptr' requested here}}
data_ptr<256> unsupported_data_space;

template <unsigned AS>
struct code_fn {
  // expected-error@+1 {{function type may not be qualified with an address space}}
  typedef void type() __attribute__((address_space(AS)));
};

code_fn<5>::type *valid_near_code_function;
code_fn<6>::type *valid_far_code_function;

// expected-note@+1 {{in instantiation of template class 'code_fn<7>' requested here}}
code_fn<7>::type *unsupported_code_function;
