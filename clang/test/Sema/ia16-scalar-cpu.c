// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c23 -DNEED386 -fsyntax-only -verify=cpu386 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i586 -target-feature -isa-386 -std=c23 -DNEED386 -fsyntax-only -verify=cpu386 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -target-feature +isa-386 -std=c23 -DENABLE386 -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -DNEED486 -fsyntax-only -verify=cpu486 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i486 -std=c23 -DNEED586 -fsyntax-only -verify=cpu586 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c23 -DSCOPED -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i586 -target-feature -cx8 -std=c23 -DNO_CX8 -fsyntax-only -verify=cx8 %s
// ok-no-diagnostics
#if ENABLE386
void enabled386(void) { __builtin_ia16_write_eflags(0); }
#endif
#if NEED386
void need386(void) {
  (void)__builtin_ia16_read_eflags(); // cpu386-error {{needs target feature 80386 or later}}
  __builtin_ia16_write_eflags(0); // cpu386-error {{needs target feature 80386 or later}}
}
#endif
#if NEED486
void need486(unsigned long *p) {
  __builtin_ia16_cpuid(0, 0, p, p, p, p); // cpu486-error {{needs target feature 80486 or later}}
}
#endif
#if NEED586
void need586(volatile unsigned long long *p, unsigned long long *e) {
  (void)__builtin_ia16_rdtsc(); // cpu586-error {{needs target feature Pentium or later}}
  (void)__builtin_ia16_rdmsr(0); // cpu586-error {{needs target feature Pentium or later}}
  __builtin_ia16_wrmsr(0, 0); // cpu586-error {{needs target feature Pentium or later}}
  (void)__builtin_ia16_read_cr4(); // cpu586-error {{needs target feature Pentium or later}}
  __builtin_ia16_write_cr4(0); // cpu586-error {{needs target feature Pentium or later}}
  (void)__builtin_ia16_cmpxchg8b(p, e, 0); // cpu586-error {{needs target feature Pentium or later}}
}
#endif
#if SCOPED
__attribute__((target("arch=i386"))) void scoped386(void) {
  __builtin_ia16_write_eflags(0);
}
__attribute__((target("arch=i486"))) void scoped486(unsigned long *p) {
  __builtin_ia16_cpuid(0, 0, p, p, p, p);
}
__attribute__((target("arch=i586"))) void scoped586(volatile unsigned long long *p, unsigned long long *e) {
  __builtin_ia16_wrmsr(0, 0);
  (void)__builtin_ia16_cmpxchg8b(p, e, 0);
}
#endif
#if NO_CX8
void disabled_cx8(volatile unsigned long long *p, unsigned long long *e) {
  (void)__builtin_ia16_cmpxchg8b(p, e, 0); // cx8-error {{needs target feature cx8}}
}
#endif
