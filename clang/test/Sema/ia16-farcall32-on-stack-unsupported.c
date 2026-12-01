// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify %s

void rejected_target(void) {
  __builtin_ia16_farcall32_on_stack(0, 0, 0, 0, 0, 0); // expected-error {{builtin is not supported on this target}}
}
