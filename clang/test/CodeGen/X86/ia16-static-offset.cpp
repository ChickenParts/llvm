// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -std=c++20 -ffreestanding -c %s -o %t.o
// RUN: llvm-readobj -r %t.o | FileCheck %s
[[clang::ia16_far, clang::ia16_saveregs]] void callback() {}
extern const unsigned short off = __builtin_ia16_offset((unsigned long)(void __far *)callback);
// CHECK: R_386_16 _Z8callbackv
