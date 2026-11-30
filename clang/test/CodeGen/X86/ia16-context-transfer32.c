// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=small -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s
#include <ia16intrin.h>

void transfer(ia16_context32_t state) {
  ia16_context_transfer32(state);
}
// CHECK-LABEL: define{{.*}} @transfer(
// CHECK: call{{.*}} void @llvm.x86.ia16.context.transfer32(ptr addrspace(2)
// CHECK-NEXT: unreachable
