// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c++20 -fsyntax-only -verify %s

[[clang::ia16_far, clang::ia16_saveregs]] void callback();
static_assert(__builtin_ia16_offset(0x12345678UL) == 0x5678);
constexpr unsigned short bad = __builtin_ia16_offset((unsigned long)(void __far *)callback); // expected-error {{constexpr variable 'bad' must be initialized by a constant expression}} expected-note {{reinterpret_cast is not allowed in a constant expression}}
static_assert(__builtin_ia16_offset((unsigned long)(void __far *)callback)); // expected-error {{static assertion expression is not an integral constant expression}} expected-note {{reinterpret_cast is not allowed in a constant expression}}
