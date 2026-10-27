// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -fno-gnu-prototype-pointer-conversion -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -pedantic-errors -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -pedantic-errors -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu99 -fgnu-prototype-pointer-conversion -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=c89 -fgnu-prototype-pointer-conversion -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Werror -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Werror=incompatible-pointer-types -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Werror -Wno-error=incompatible-pointer-types -fsyntax-only -verify=enabled %s

// RUN: %clang_cc1 -std=gnu89 -fgnu-prototype-pointer-conversion -Wno-incompatible-pointer-types -fsyntax-only -verify=ignored %s
// ignored-no-diagnostics

struct header { int size; };
struct message { struct header header; int data; };
void send(struct header *); // enabled-note {{passing argument to parameter here}} strict-note {{passing argument to parameter here}}
void test(struct message *message) {
  send(message); // enabled-warning {{incompatible pointer types passing}} strict-error {{incompatible pointer types passing}}
}
void indirect(void (*fn)(struct header *), struct message *message) {
  fn(message); // enabled-warning {{incompatible pointer types passing}} strict-error {{incompatible pointer types passing}}
}
