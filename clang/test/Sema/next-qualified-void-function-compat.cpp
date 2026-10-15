// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c++17 -fnext-pointer-target-qualifier-compat -verify %s

static void callback(void);
static const void (*qualified_callback)(void) = callback; // expected-error {{different return type ('const void' vs 'void')}}
