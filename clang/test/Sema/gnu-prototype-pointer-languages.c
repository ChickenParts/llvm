// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-prototype-pointer-conversion -fsyntax-only -verify=objc %s
// RUN: %clang_cc1 -x c++ -std=gnu++98 -fgnu-prototype-pointer-conversion -fsyntax-only -verify=cpp %s
struct A; struct B;
void takes(struct A *); // objc-note {{passing argument to parameter here}} cpp-note {{candidate function not viable}}
void test(struct B *b) {
  takes(b); // objc-error {{incompatible pointer types passing}} cpp-error {{no matching function for call to 'takes'}}
}
