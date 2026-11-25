// RUN: %clang_cc1 -triple ia16-none-elf -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-none-elf -DOTHER_TARGET -fsyntax-only -verify=other %s

#ifndef OTHER_TARGET
void calls(int n, void *r) {
  __builtin_ia16_intcall(n, r); // expected-error {{must be a constant integer}}
  __builtin_ia16_intcall(-1, r); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall(256, r); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_axbx(n, 0x0e00, 7); // expected-error {{must be a constant integer}}
  __builtin_ia16_intcall_axbx(-1, 0x0e00, 7); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_axbx(256, 0x0e00, 7); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_ax(n, 0x0e00); // expected-error {{must be a constant integer}}
  __builtin_ia16_intcall_ax(-1, 0x0e00); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_ax(256, 0x0e00); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_ax_flags(n, 0x0100); // expected-error {{must be a constant integer}}
  __builtin_ia16_intcall_ax_flags(-1, 0x0100); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall_ax_flags(256, 0x0100); // expected-error {{outside the valid range}}
  __builtin_ia16_intcall(0, r);
  __builtin_ia16_intcall(255, r);
  __builtin_ia16_intcall_axbx(0, 0x0e00, 7);
  __builtin_ia16_intcall_axbx(255, 0x0e00, 7);
  __builtin_ia16_intcall_ax(0, 0x0e00);
  __builtin_ia16_intcall_ax(255, 0x0e00);
  (void)__builtin_ia16_intcall_ax_flags(0, 0x0100);
  (void)__builtin_ia16_intcall_ax_flags(255, 0x0100);
  __builtin_ia16_farcall(0x12345678UL, r);
}
#else
void calls(void *r) {
  __builtin_ia16_intcall(21, r); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_intcall_axbx(21, 0x0e00, 7); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_intcall_ax(21, 0x0e00); // other-error {{builtin is not supported on this target}}
  (void)__builtin_ia16_intcall_ax_flags(21, 0x0100); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_farcall(0x12345678UL, r); // other-error {{builtin is not supported on this target}}
}
#endif
