// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c++20 -fsyntax-only -verify %s

template <unsigned AS>
// expected-error@+1 {{address space 259 is not supported for data}}
using data_ptr = unsigned short __attribute__((address_space(AS))) *;

data_ptr<258> ss_data_space;
// expected-note@+1 {{in instantiation of template type alias 'data_ptr' requested here}}
data_ptr<259> unsupported_data_space;
