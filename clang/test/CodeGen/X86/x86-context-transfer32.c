// RUN: %clang_cc1 -triple i386-none-elf -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s
#include <x86contextintrin.h>
void transfer(x86_context32_t state) {
  x86_context_transfer32(state);
}
// CHECK-LABEL: define{{.*}} @transfer(
// CHECK: call void @llvm.x86.context.transfer32(ptr
// CHECK-NEXT: unreachable
