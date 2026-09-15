// RUN: %clang_cc1 -triple i386-none-elf -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-none-elf -emit-llvm -o - %s | FileCheck %s

// IA16's ES override must not change the generic x86 immediate constraint.
void immediate_e(void) {
  __asm__ volatile("" : : "e"(123));
}
// CHECK-LABEL: define{{.*}} @immediate_e
// CHECK: asm sideeffect "", "e,{{.*}}"(i32 123)
