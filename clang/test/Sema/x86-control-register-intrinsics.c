// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=c23 -fsyntax-only -verify=wrong %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -fsyntax-only -verify=wrong %s

#if defined(__i386__) && !defined(__ia16__)
unsigned long read_cr0(void) { return __builtin_x86_read_cr0(); }
unsigned long read_cr4(void) { return __builtin_x86_read_cr4(); }
#elif defined(__x86_64__)
void wrong_x86_64(void) {
  (void)__builtin_x86_read_cr0(); // wrong-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_cr4(); // wrong-error {{builtin is not supported on this target}}
}
#else
void wrong_ia16(void) {
  (void)__builtin_x86_read_cr0(); // wrong-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_cr4(); // wrong-error {{builtin is not supported on this target}}
}
#endif
