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

; No hardware return frame is read. The provider DS/SS base is shared by the
; snapshot pointer ABI, and MOV SS is immediately followed by MOV ESP.
; CHECK-LABEL: owned_far_jump_entry:
; CHECK: pushfl
; CHECK-NEXT: cli
; CHECK-NEXT: pushal
; CHECK: movl %esp, %ebx
; CHECK: movw %ax, %fs
; CHECK: movl $32, %eax
; CHECK-NEXT: movw %ax, %ds
; CHECK-NEXT: movw %ax, %es
; CHECK: movl $far_jump_stack_top, %edi
; CHECK: movw %ax, %ss
; CHECK-NEXT: movl %edi, %esp
; CHECK: subl $68, %esp
; CHECK: movl %esp, %edi
; CHECK: movl %fs:{{.*}}(%ebx), %eax
; CHECK: movl %eax, %ds:{{.*}}(%edi)
; CHECK: cld
; CHECK-NOT: iretl
; CHECK-NOT: lretl
; CHECK-NOT: retl
