// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -emit-obj -O0 %s -o %t
// RUN: llvm-objdump -d %t | FileCheck %s
// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -emit-obj -O2 %s -o %t
// RUN: llvm-objdump -d %t | FileCheck %s
// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -emit-obj -Oz %s -o %t
// RUN: llvm-objdump -d %t | FileCheck %s
// REQUIRES: x86-registered-target

[[clang::x86_cpl3_interrupt_thunk(0x81)]]
void resume_provider(void);
void resume_provider(void) {}
// CHECK-LABEL: <resume_provider>:
// CHECK-NEXT: cd 81
// CHECK-NEXT: 0f 0b

[[clang::x86_cpl3_interrupt_thunk(3)]]
static void vector_three(void) {}
// CHECK-LABEL: <vector_three>:
// CHECK-NEXT: cd 03
// CHECK-NEXT: 0f 0b

void *get_vector_three(void) { return (void *)&vector_three; }
