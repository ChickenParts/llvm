// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=small -fsyntax-only -verify=ok %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=large -fsyntax-only -verify=model %s
// RUN: %clang_cc1 -triple x86_64-none-elf -fsyntax-only -verify=other %s
// ok-no-diagnostics
void test(void) {
  __builtin_x86_context_transfer32(0, 0, 0, 0, 0, 0, 0, 0,
                                    0, 0, 0, 0, 0, 0, 0, 0); // cpu-error@-1 {{requires a function target of 80386 or later}} model-error@-1 {{requires the tiny or small memory model}} other-error@-1 {{builtin is not supported on this target}}
}
