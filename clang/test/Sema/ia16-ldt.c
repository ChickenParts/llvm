// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c23 -DIA16_OLD -fsyntax-only -verify=old %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i586 -target-feature -isa-386 -std=c23 -DIA16_OLD -fsyntax-only -verify=old %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c23 -DIA16_SCOPED -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -DIA16_OK -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=tiny -I %S/../../lib/Headers -std=c23 -DIA16_HEADER -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -I %S/../../lib/Headers -std=c23 -DIA16_HEADER -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=medium -I %S/../../lib/Headers -std=c23 -DIA16_HEADER -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=compact -I %S/../../lib/Headers -std=c23 -DIA16_HEADER -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -I %S/../../lib/Headers -std=c23 -DIA16_HEADER -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -DIA16_WRONG -fsyntax-only -verify=wrong %s
// ok-no-diagnostics

#if defined(IA16_HEADER)
#include <ia16intrin.h>
void set_task(unsigned short selector) { __ia16_lldt(selector); }
unsigned short get_task(void) { return __ia16_sldt(); }
#elif defined(IA16_OLD)
void old_task_register(void) {
  __builtin_ia16_lldt(0); // old-error {{needs target feature 80386 or later}}
  (void)__builtin_ia16_sldt(); // old-error {{needs target feature 80386 or later}}
}
#elif defined(IA16_SCOPED)
__attribute__((target("arch=i386"))) void scoped_task_register(void) {
  __builtin_ia16_lldt(0);
  (void)__builtin_ia16_sldt();
}
#elif defined(IA16_OK)
void set_task(unsigned short selector) { __builtin_ia16_lldt(selector); }
unsigned short get_task(void) { return __builtin_ia16_sldt(); }
#elif defined(IA16_WRONG)
void wrong_arch(void) {
  __builtin_ia16_lldt(0); // wrong-error {{builtin is not supported on this target}}
  (void)__builtin_ia16_sldt(); // wrong-error {{builtin is not supported on this target}}
}
#endif
