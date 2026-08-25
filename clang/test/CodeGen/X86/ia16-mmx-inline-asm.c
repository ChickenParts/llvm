// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -target-feature +mmx -emit-llvm -o - %s | FileCheck %s

typedef long long __m64 __attribute__((vector_size(8), aligned(8)));

void consume_mmx(__m64 value) {
  __asm__ volatile("" : : "y"(value));
}

// CHECK-LABEL: define{{.*}} void @consume_mmx
// CHECK: call void asm sideeffect "", "y
