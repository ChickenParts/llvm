; RUN: llc -mtriple=i386-unknown-linux-elf -verify-machineinstrs -o - %s | FileCheck %s
; RUN: llc -O2 -mtriple=i386-unknown-linux-elf -verify-machineinstrs -o - %s | FileCheck %s

@far_jump_stack_top = external global [0 x i8], align 16

define void @owned_far_jump_entry(ptr %state) noreturn nounwind #0 {
entry:
  unreachable
}

attributes #0 = {
  noinline noipa "disable-tail-calls"="true"
  "x86-owned-far-jump32-stack-top"="far_jump_stack_top"
  "x86-owned-far-jump32-data-selector"="32"
  "x86-owned-far-jump32-stack-selector"="40"
}

; No hardware return frame is read. Copy from the still-cached incoming SS to
; provider DS before loading provider SS; never reload the saved SS selector.
; CHECK-LABEL: owned_far_jump_entry:
; CHECK: pushfl
; CHECK-NEXT: cli
; CHECK-NEXT: pushal
; CHECK: movl %esp, %ebx
; CHECK-NOT: movw %ax, %fs
; CHECK: movl $32, %eax
; CHECK-NEXT: movw %ax, %ds
; CHECK-NEXT: movw %ax, %es
; CHECK: movl $far_jump_stack_top, %edi
; CHECK-NEXT: subl $52, %edi
; CHECK-COUNT-8: movl %ss:
; CHECK-COUNT-6: movw %ss:
; CHECK: movl %ss:56(%ebx), %eax
; CHECK-NOT: movw {{.*}}, %fs
; CHECK-NOT: movw %ax, %fs
; CHECK-NOT: movl %fs:
; CHECK: movl %edi, %edx
; CHECK-NEXT: subl $16, %edx
; CHECK: movl $40, %eax
; CHECK-NEXT: movw %ax, %ss
; CHECK-NEXT: movl %edx, %esp
; CHECK: cld
; CHECK-NOT: iretl
; CHECK-NOT: lretl
; CHECK-NOT: retl
