// RUN: %clang_cc1 -std=gnu89 -fgnu-escaped-hash -verify -E %s

#define BAD(x) #0 // expected-error {{'#' is not followed by a macro parameter}}

#define PASTE_NONEMPTY(x) \# ## x
PASTE_NONEMPTY(0) // expected-error {{pasting formed '#0', an invalid preprocessing token}}
