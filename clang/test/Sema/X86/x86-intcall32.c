// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=gnu23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=gnu23 -fsyntax-only -DTEST_UNSUPPORTED -verify=unsupported %s
// RUN: %clang_cc1 -triple ia16-unknown-none-elf -target-cpu 80386 -mmemory-model=small -std=gnu23 -fsyntax-only -DTEST_UNSUPPORTED -verify=unsupported %s

#if defined(TEST_UNSUPPORTED)
void unsupported(void *regs) {
  __builtin_x86_intcall32(0x31, regs); // unsupported-error {{builtin is not supported on this target}}
}
#else
void valid_vectors(void *regs) {
  __builtin_x86_intcall32(0, regs);
  __builtin_x86_intcall32(255, regs);
}

void invalid_vectors(void *regs, unsigned vector) {
  __builtin_x86_intcall32(vector, regs); // expected-error {{must be a constant integer}}
  __builtin_x86_intcall32(-1, regs); // expected-error {{outside the valid range}}
  __builtin_x86_intcall32(256, regs); // expected-error {{outside the valid range}}
}
#endif
