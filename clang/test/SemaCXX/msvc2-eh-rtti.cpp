// RUN: %clang_cc1 -triple i686-pc-windows-msvc -std=c++14 -fmsvc2-eh -fsyntax-only -verify %s

namespace std {
class type_info;
}

struct Base {
  virtual ~Base();
};
struct Derived : Base {};

void test_rtti(Base *value) {
  (void)typeid(*value); // expected-error {{use of typeid requires -frtti}}
  (void)dynamic_cast<Derived *>(value); // expected-error {{use of dynamic_cast requires -frtti}}
}
