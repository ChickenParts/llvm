// RUN: %clang_cc1 -triple i386-unknown-none-elf -I %S/../../lib/Headers -std=c23 -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=c23 -fsyntax-only -verify=wrong %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -fsyntax-only -verify=wrong %s
// ok-no-diagnostics

#if defined(__ia16__)
void wrong_ia16(void) {
  __builtin_x86_lldt(0); // wrong-error {{builtin is not supported on this target}}
  (void)__builtin_x86_sldt(); // wrong-error {{builtin is not supported on this target}}
}
#elif defined(__i386__)
#include <x86contextintrin.h>
void set_task(unsigned short selector) { x86_lldt(selector); }
unsigned short get_task(void) { return x86_sldt(); }
#elif defined(__x86_64__)
void wrong_x86_64(void) {
  __builtin_x86_lldt(0); // wrong-error {{builtin is not supported on this target}}
  (void)__builtin_x86_sldt(); // wrong-error {{builtin is not supported on this target}}
}
#endif
