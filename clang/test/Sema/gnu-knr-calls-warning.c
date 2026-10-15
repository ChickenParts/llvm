// RUN: %clang_cc1 -std=gnu89 -fgnu-knr-calls -fsyntax-only -verify %s

int external_without_prototype();

int call_external_without_prototype(void) {
  return external_without_prototype(1); // expected-warning {{passing arguments to 'external_without_prototype' without a prototype is deprecated in all versions of C and is not supported in C23}}
}

int defined_without_prototype(value) // expected-warning {{a function definition without a prototype is deprecated in all versions of C and is not supported in C23}}
int value;
{
  return value;
}

int call_defined_without_prototype(void) {
  return defined_without_prototype(1); // expected-warning {{passing arguments to 'defined_without_prototype' without a prototype is deprecated in all versions of C and is not supported in C23}}
}
