// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-none-elf -DOTHER_TARGET -fsyntax-only -verify=other %s
#ifdef OTHER_TARGET
void wrong_target(void) {
  __builtin_ia16_intcall_on_stack(0x60, 0, 0, 0, 0, 0, 0); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_intcall_on_stack_ax(0x60, 0, 0, 0, 0, 0, 0); // other-error {{builtin is not supported on this target}}
}
#else
void variable_vector(int vector) {
  __builtin_ia16_intcall_on_stack(vector, 0, 0, 0, 0, 0, 0); // expected-error {{must be a constant integer}}
}
void negative_vector(void) {
  __builtin_ia16_intcall_on_stack(-1, 0, 0, 0, 0, 0, 0); // expected-error {{outside the valid range}}
}
void oversized_vector(void) {
  __builtin_ia16_intcall_on_stack(256, 0, 0, 0, 0, 0, 0); // expected-error {{outside the valid range}}
}
void oversized_image(void) {
  __builtin_ia16_intcall_on_stack(0x60, 0, 0, 0, 32757, 0, 0); // expected-error {{outside the valid range}}
}
void ax_variable_vector(int vector) {
  __builtin_ia16_intcall_on_stack_ax(vector, 0, 0, 0, 0, 0, 0); // expected-error {{must be a constant integer}}
}
void ax_negative_vector(void) {
  __builtin_ia16_intcall_on_stack_ax(-1, 0, 0, 0, 0, 0, 0); // expected-error {{outside the valid range}}
}
void ax_oversized_vector(void) {
  __builtin_ia16_intcall_on_stack_ax(256, 0, 0, 0, 0, 0, 0); // expected-error {{outside the valid range}}
}
void ax_oversized_image(void) {
  __builtin_ia16_intcall_on_stack_ax(0x60, 0, 0, 0, 32757, 0, 0); // expected-error {{outside the valid range}}
}
#endif
