// RUN: %clang_cc1 -triple ia16-none-elf -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-none-elf -DOTHER_TARGET -fsyntax-only -verify=other %s

#ifndef OTHER_TARGET
void calls(int n, void *r) {
  __builtin_ia16_intcall(n, r); // expected-error {{must be a constant integer}}
  __builtin_ia16_intcall(-1, r); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall(256, r); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall(0, r);
  __builtin_ia16_intcall(255, r);
  __builtin_ia16_farcall(0x12345678UL, r);
}
#else
void calls(void *r) {
  __builtin_ia16_intcall(21, r); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_farcall(0x12345678UL, r); // other-error {{builtin is not supported on this target}}
}
#endif
