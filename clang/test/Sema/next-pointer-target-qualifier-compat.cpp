// RUN: %clang_cc1 -std=c++17 -fnext-pointer-target-qualifier-compat -verify %s

void take_const_pointer(const int **); // expected-note {{candidate function not viable}}
void cxx_nested_qualification_is_unchanged(int **p) {
  take_const_pointer(p); // expected-error {{no matching function for call to 'take_const_pointer'}}
}
