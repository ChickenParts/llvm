// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Wno-deprecated-non-prototype -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fgnu-knr-calls -Wno-deprecated-non-prototype -fsyntax-only -verify=knr %s
// knr-no-diagnostics
struct A; struct B;
void defined(x) struct A *x; {}
void check(struct B *b) { defined(b); } // strict-error {{incompatible pointer types passing}}
