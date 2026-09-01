// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=c++17 \
// RUN:   -emit-llvm -o - %s | FileCheck %s
//
// Watcom IA-16 is a distinct function type. The Itanium mangler must
// encode it rather than reaching llvm_unreachable when it appears in
// a template argument.

template <typename Fn> static int use(Fn fn) { return fn(1, 2); }

int __attribute__((watcall)) target(int, int);
int instantiate() { return use(target); }

// CHECK: @_ZL3useIPU7watcallFiiiEEiT_
// CHECK: call x86_watcallcc
