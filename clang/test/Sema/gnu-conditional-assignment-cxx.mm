// RUN: %clang_cc1 -x c++ -std=c++11 -fgnu-conditional-lvalues -verify=CPP %s
// RUN: %clang_cc1 -x objective-c++ -std=c++11 -fgnu-conditional-lvalues -verify=OBJCXX %s

void standard_conditional_lvalue(bool Choose, int &A, int &B) {
  (Choose ? A : B) = 1;
  (Choose ? A : B) += 1;
  ++(Choose ? A : B);
  (void)&(Choose ? A : B);
}

void standard_conditional_prvalue(bool Choose, int &A) {
  (Choose ? A : 1) = 1; // CPP-error {{expression is not assignable}} OBJCXX-error {{expression is not assignable}}
}
