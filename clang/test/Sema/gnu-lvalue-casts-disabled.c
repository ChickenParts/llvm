// RUN: %clang_cc1 -std=gnu89 -verify %s
// RUN: %clang_cc1 -std=gnu++98 -x c++ -DCPP_CONTROL -fgnu-lvalue-casts -verify=CPP %s

#ifndef CPP_CONTROL
void test(int value) {
  int object = 0;
  (int)object = value; // expected-error {{assignment to cast is illegal}}
}
#else
// CPP-error@+3 {{assignment to cast is illegal, lvalue casts are not supported}}
void cpp_control(int value) {
  int object = 0;
  (int)object = value;
}
#endif
