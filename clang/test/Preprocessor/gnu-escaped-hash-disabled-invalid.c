// RUN: %clang_cc1 -std=gnu89 -verify -E %s
// RUN: %clang_cc1 -std=gnu89 -fno-gnu-escaped-hash -verify -E %s

#define BAD(x) \#0 // expected-error {{'#' is not followed by a macro parameter}}
