// REQUIRES: x86-registered-target
// RUN: %clang --target=i386-unknown-none-elf -march=i386 -ffreestanding -fno-unwind-tables -fno-asynchronous-unwind-tables -mgeneral-regs-only -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s

#include <x86contextintrin.h>
#include <x86interruptintrin.h>

[[noreturn]] void launch(const x86_v86_context_t *context) {
  x86_enter_v86(context);
}
// CHECK-LABEL: launch:
// CHECK: cli
// CHECK-COUNT-6: pushl %eax
// CHECK: andl $16341, %eax
// CHECK: orl $131074, %eax
// CHECK-COUNT-3: pushl %eax
// CHECK: iretl

extern volatile unsigned int captured;
[[clang::x86_owned_v86_interrupt32(16, 16)]]
void irq(x86_owned_v86_interrupt32_state_t *state) {
  captured = state->es;
}
// CHECK-LABEL: irq:
// CHECK: pushal
// CHECK: movzwl %ss:32(%ebp), %eax
// CHECK: movzwl %ss:28(%ebp), %eax
// CHECK: movzwl %ss:20(%ebp), %eax
// CHECK: movzwl %ss:24(%ebp), %eax
// CHECK: popal
// CHECK-NEXT: iretl

extern unsigned char v86_top[];
[[clang::x86_owned_v86_shared32(16, 16, &v86_top)]]
void shared(x86_owned_v86_shared32_state_t *state, unsigned has_error,
            unsigned error) {
  captured = error;
  if (has_error)
    ++state->eip;
}
// CHECK-LABEL: shared:
// CHECK: cmpl $v86_top-36, %esp
// CHECK: cmpl $v86_top-40, %esp
// CHECK: hlt
// CHECK: testl $131072, %ss:8(%esp)
// CHECK: testl $131072, %ss:12(%esp)
// CHECK: popal
// CHECK-NEXT: addl $8, %esp
// CHECK-NEXT: iretl

[[clang::x86_owned_v86_exception32(16, 16)]]
void fault(x86_owned_v86_exception32_state_t *state, unsigned int error) {
  captured = error;
  ++state->eip;
}
// CHECK-LABEL: fault:
// CHECK: movl %ss:-4(%ebp), %eax
// CHECK: movzwl %ds:52(%edi), %eax
// CHECK: popal
// CHECK-NEXT: addl $4, %esp
// CHECK-NEXT: iretl
