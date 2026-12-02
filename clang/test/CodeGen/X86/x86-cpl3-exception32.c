// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -ffreestanding -mrelocation-model static -O0 -S %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -ffreestanding -mrelocation-model static -O2 -S %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -ffreestanding -mrelocation-model static -Oz -S %s -o - | FileCheck %s
// REQUIRES: x86-registered-target

#include <x86interruptintrin.h>

[[clang::x86_owned_cpl3_exception32(0x48, 0x48)]]
void fault(x86_owned_cpl3_exception32_state_t *state, unsigned error) {
  ++state->eip;
  state->eax = error;
}

// CHECK-LABEL: fault:
// CHECK: addl $52, %ebp
// CHECK: movl %ss:-4(%ebp), %eax
// CHECK-NEXT: movl %eax, %ss:4(%esp)
// CHECK: movl %eax, %ss:(%ebp)
// CHECK: popal
// CHECK-NEXT: addl $4, %esp
// CHECK-NEXT: iretl

[[clang::x86_owned_cpl3_exception32_stack16(0x48, 0x48, 0x58)]]
void fault16(x86_owned_cpl3_exception32_state_t *state, unsigned error) {
  ++state->eip;
  state->eax = error;
}

// CHECK-LABEL: fault16:
// CHECK: lssl %ss:(%esi), %esp
// CHECK-NEXT: popal
// CHECK-NEXT: addw $4, %sp
// CHECK-NEXT: iretl
