// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -O0 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'
// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -O2 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'
// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -DCASE=1 -O2 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'
// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -DCASE=2 -O2 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'
// RUN: not %clang_cc1 -triple aarch64-unknown-none-elf -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -O2 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'
// RUN: not %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -ffreestanding -std=c23 -fobjc-runtime=yolk-1.0 -fblocks -O2 -emit-obj -o %t.o %s 2>&1 | FileCheck %s --implicit-check-not='Stack dump' --implicit-check-not='Assertion' --implicit-check-not='PLEASE submit a bug report'

#if CASE == 0
void allocate(Class c) {
  id x = [c new];
  (void)x;
}
#elif CASE == 1
id return_untyped(Class c) { return [c alloc]; }
#elif CASE == 2
void discard_untyped(id object) { [object undeclared]; }
#endif

// CHECK: warning: {{(class|instance)}} method '{{[+-](new|alloc|undeclared)}}' not found
// CHECK: error: Yolk Objective-C ABI v1: unsupported untyped method dispatch
