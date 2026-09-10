// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu++23 -fsyntax-only -verify %s

struct Device {
  [[clang::ia16_far, clang::ia16_saveregs]] void callback(); // expected-error {{IA16 far callback cannot be a C++ instance method}}
};

[[clang::ia16_far, clang::ia16_saveregs]] void callback(void) {}
[[clang::ia16_far]] void ordinary_far(void) {}

using callback_pointer_type = decltype(callback) *;
using ordinary_far_pointer_type = decltype(ordinary_far) *;
callback_pointer_type callback_pointer = callback;
ordinary_far_pointer_type ordinary_far_pointer = ordinary_far;
ordinary_far_pointer_type ordinary_far_cast =
    (ordinary_far_pointer_type)callback_pointer; // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
callback_pointer_type callback_cast =
    (callback_pointer_type)ordinary_far_pointer; // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
