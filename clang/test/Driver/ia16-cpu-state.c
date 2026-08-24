// RUN: not %clang_cc1 -triple ia16-none-elf \
// RUN:   -fcf-protection=return -emit-llvm -o - %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu 8086 \
// RUN:   -fcf-protection=return -emit-llvm -o - %s 2>&1 | FileCheck %s --check-prefix=RETURN
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu 80386 \
// RUN:   -fcf-protection=branch -emit-llvm -o - %s 2>&1 | FileCheck %s --check-prefix=BRANCH

// DEFAULT: error: option 'cf-protection=return' cannot be specified on this target
// RETURN: error: option 'cf-protection=return' cannot be specified on this target
// BRANCH: error: option 'cf-protection=branch' cannot be specified on this target

int value;
