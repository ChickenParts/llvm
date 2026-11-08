// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

[[clang::ia16_far, clang::ia16_saveregs]] void callback(void);
unsigned long variable;
unsigned short bad = __builtin_ia16_offset(variable); // expected-error {{initializer element is not a compile-time constant}}
_Static_assert(__builtin_ia16_offset(0x12345678UL) == 0x5678, "literal");
enum { bad_enum = __builtin_ia16_offset((unsigned long)(void __far *)callback) }; // expected-error {{expression is not an integer constant expression}} expected-note {{this conversion is not allowed in a constant expression}}
_Static_assert(__builtin_ia16_offset((unsigned long)(void __far *)callback), "symbol"); // expected-error {{not an integral constant expression}} expected-note {{this conversion is not allowed in a constant expression}}
int f(int x) {
  switch (x) {
  case __builtin_ia16_offset((unsigned long)(void __far *)callback): // expected-error {{expression is not an integer constant expression}} expected-note {{this conversion is not allowed in a constant expression}}
    return 1;
  }
  return 0;
}
