// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c++17 \
// RUN:   -ast-print %s | FileCheck %s

using Fn = int __attribute__((watcall)) (int, int);
Fn *pointer;

// CHECK: using Fn = int (int, int) __attribute__((watcall));
// CHECK-NOT: __attribute__(())
