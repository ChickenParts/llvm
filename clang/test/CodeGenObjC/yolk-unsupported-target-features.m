// RUN: not %clang_cc1 -triple x86_64-pc-windows-msvc -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'
// RUN: not %clang_cc1 -triple i386-unknown-none -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'
// RUN: not %clang_cc1 -triple powerpc64le-unknown-none-elf -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'
// RUN: not %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +f -target-abi lp64f -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'
// RUN: not %clang_cc1 -triple riscv64be-unknown-none-elf -target-abi lp64 -x objective-c -ffreestanding -fobjc-runtime=yolk-1.0 -fblocks -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'

int (^global)(void) = ^{ return 1; };
int f(int x) { int (^b)(void) = ^{ return x; }; return b(); }
void g(void) { @autoreleasepool { } }

// CHECK: error: Yolk Objective-C ABI v1: unsupported targets other than x86-64, AArch64, and RISC-V ELF LP64 little-endian (RISC-V lp64/lp64d)
