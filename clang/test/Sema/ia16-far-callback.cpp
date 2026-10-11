// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu++23 -fsyntax-only -verify %s

struct Device {
  [[clang::ia16_far, clang::ia16_saveregs]] void callback(); // expected-error {{IA16 far callback cannot be a C++ instance method}}
};
