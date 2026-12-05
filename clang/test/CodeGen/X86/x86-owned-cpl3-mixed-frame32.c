// REQUIRES: x86-registered-target
// RUN: %clang -target i386-none-elf -march=i386 -ffreestanding -mgeneral-regs-only -std=c23 -fno-pic -S -O2 %s -o - | FileCheck %s
// RUN: %clang -target i386-none-elf -march=i386 -ffreestanding -mgeneral-regs-only -std=c23 -fno-pic -emit-llvm -S %s -o - | FileCheck %s --check-prefix=IR

#include <x86interruptintrin.h>

extern unsigned char provider_top[];
[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &provider_top)]]
void shared_gate(x86_owned_cpl3_interrupt32_state_t *state, unsigned has_error,
                 unsigned error_code) {
  state->eax = error_code;
  if (has_error)
    ++state->eip;
}

// CHECK-LABEL: shared_gate:
// CHECK: cli
// CHECK: cmpl $provider_top-20, %esp
// CHECK: cmpl $provider_top-24, %esp
// CHECK: hlt
// CHECK: pushal
// CHECK: movl {{(%ss:)?}}-8(%ebp), %eax
// CHECK: movl %eax, {{(%ss:)?}}4(%esp)
// CHECK: movl {{(%ss:)?}}-4(%ebp), %eax
// CHECK: movl %eax, {{(%ss:)?}}8(%esp)
// CHECK: lssl
// CHECK: popal
// CHECK-NEXT: addw $8, %sp
// CHECK-NEXT: iretl
// IR: "x86-owned-cpl3-mixed-frame32-stack-top"="provider_top"
