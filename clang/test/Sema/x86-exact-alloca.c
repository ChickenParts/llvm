// RUN: not %clang_cc1 -triple i386-unknown-none-elf -std=gnu23 \
// RUN:   -ffreestanding -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CONTEXT
// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -std=gnu23 \
// RUN:   -ffreestanding -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=TARGET

void ordinary(void) {
  (void)__builtin_x86_alloca_exact(5);
}

// CONTEXT: error: exact stack allocation is only supported in an x86 interrupt handler
// TARGET: error: builtin is not supported on this target
