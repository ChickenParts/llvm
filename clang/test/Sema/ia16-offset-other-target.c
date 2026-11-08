// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -pedantic-errors -fsyntax-only -verify %s
_Static_assert(__builtin_ia16_offset(0x12345678UL) == 0x5678, "offset"); // expected-error {{not an integral constant expression}}
