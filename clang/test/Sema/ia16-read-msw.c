// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -std=c23 -ffreestanding -fsyntax-only -verify=old %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu v20 -std=c23 -ffreestanding -fsyntax-only -verify=old %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 80286 -std=c23 -ffreestanding -fsyntax-only -verify=new %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=c23 -ffreestanding -fsyntax-only -verify=new %s
// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -ffreestanding -fsyntax-only -verify=wrong -DWRONG_TARGET %s

#ifndef WRONG_TARGET
// new-no-diagnostics
unsigned short read_msw(void) {
  return __builtin_ia16_read_msw(); // old-error {{80286 or later}}
}

__attribute__((target("arch=80286")))
unsigned short read_msw_286(void) {
  return __builtin_ia16_read_msw();
}
#else
unsigned short read_msw(void) {
  return __builtin_ia16_read_msw(); // wrong-error {{not supported on this target}}
}
#endif
