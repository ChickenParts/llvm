// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -mrelocation-model static -O2 -S %s -o - | FileCheck %s
// REQUIRES: x86-registered-target

#include <x86interruptintrin.h>

[[clang::x86_owned_mixed_debug32(0x48, 0x48, 3)]]
void debug_gate(x86_owned_mixed_debug32_state_t *state) {
  state->eflags = (state->eflags | 0x10000) & ~0x100u;
}

// CHECK-LABEL: debug_gate:
// CHECK: movzwl %ss:4(%ebp), %ebx
// CHECK: testl $3, %ebx
// CHECK: movzwl %ss:16(%ebp), %eax
// CHECK: leal 12(%ebp), %edx
// CHECK: andl $67797, %eax
// CHECK: popal
// CHECK-NEXT: iretl

[[clang::x86_owned_mixed_debug32(0x48, 0x48, 0)]]
void plain_debug_gate(x86_owned_mixed_debug32_state_t *state) {
  state->eflags = (state->eflags | 0x10000) & ~0x100u;
}

// CHECK-LABEL: plain_debug_gate:
// CHECK-NOT: orl $-257
// CHECK-NOT: andl $67797
// CHECK: andl $2261, %eax
// CHECK: iretl
