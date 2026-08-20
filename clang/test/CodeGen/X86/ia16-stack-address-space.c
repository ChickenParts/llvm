// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=tiny -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=small -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=medium -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=compact -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=compact -O0 -S -o /dev/null %s
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -O2 -S -o /dev/null %s

// COMMON: target datalayout = "{{.*}}A2{{.*}}"
// NEAR: target datalayout = "{{.*}}p:16:16{{.*}}p2:16:16{{.*}}"
// FAR: target datalayout = "{{.*}}p:32:16{{.*}}p2:16:16{{.*}}"

unsigned short stack_object(unsigned short x) {
  volatile unsigned short local = x;
  return local + 1;
}

// COMMON-LABEL: define{{.*}} i16 @stack_object
// COMMON: alloca i16, align 2, addrspace(2)
