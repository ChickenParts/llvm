// RUN: not %clang_cc1 -triple aarch64-unknown-none -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'
// RUN: not %clang_cc1 -triple i386-unknown-none -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'

int (^global)(void) = ^{ return 1; };
int f(int x) { int (^b)(void) = ^{ return x; }; return b(); }
void g(void) { @autoreleasepool { } }

// CHECK: error: Yolk Objective-C ABI v1: unsupported targets other than x86-64 ELF LP64 little-endian
