// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80286 -mmemory-model=tiny -ffreestanding -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -ffreestanding -fsyntax-only -verify=model %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -ffreestanding -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -fsyntax-only -verify=target %s

// ok-no-diagnostics
void copy(void) {
  __builtin_ia16_pm_memmove32(32, 0x10000UL, 40, 0x20000UL, 3, 1);
  // cpu-error@-1 {{requires a function target of 80386 or later}}
  // model-error@-2 {{requires the tiny or small memory model}}
  // target-error@-3 {{not supported on this target}}
}
