// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c23 -fsyntax-only -DOLD %s 2>&1 | FileCheck %s --check-prefix=OLD
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -fsyntax-only -DBAD %s 2>&1 | FileCheck %s --check-prefix=BAD
// RUN: not %clang_cc1 -triple x86_64-none-elf -std=c23 -fsyntax-only -DWRONG %s 2>&1 | FileCheck %s --check-prefix=WRONG
#if OLD
void old_cpu(void) { (void)__builtin_ia16_read_cr0(); }
// OLD: IA16 mode-control builtin requires a function target of 80386 or later
#endif
#if BAD
void bad_direction(void) { __builtin_ia16_mode_switch(8, 16, 16, 16, 2); }
// BAD: error: argument value 2 is outside the valid range [0, 1]
#endif
#if WRONG
void wrong_target(void) { (void)__builtin_ia16_read_cr0(); }
// WRONG: error: {{.*}}not supported{{.*}}target
#endif
