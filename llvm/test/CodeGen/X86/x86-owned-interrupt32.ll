; RUN: llc -mtriple=i386-unknown-linux-elf -verify-machineinstrs -o - %s | FileCheck %s

; The function body has an ordinary C ABI. The assembly printer wraps it in a
; same-CPL interrupt entry which moves to provider-owned segments and stack.
; CHECK-LABEL: owned_gate:
; CHECK: pushal
; CHECK: movl %esp, %ebx
; CHECK: movw %bp, %fs
; CHECK: movl $32, %eax
; CHECK: movw %ax, %ds
; CHECK: movw %ax, %es
; CHECK: movl $48, %eax
; CHECK: movw %ax, %ss
; CHECK-NEXT: movl $gate_stack_top, %esp
; CHECK: movl %fs:{{.*}}(%ebx), %eax
; CHECK: movzwl %fs:56(%ebx), %eax
; CHECK: movl %eax, %ds:56(%edi)
; CHECK: movl $0, %eax
; CHECK-NEXT: movw %ax, %fs
; CHECK-NEXT: movw %ax, %gs
; CHECK-NEXT: cld
; CHECK: calll [[BODY:.Ltmp[0-9]+]]
; CHECK: andl $2261, %eax
; CHECK: andl $-2262, %edx
; CHECK: orl %eax, %edx
; CHECK: movzwl %fs:(%ebx), %eax
; CHECK-NEXT: movw %ax, %ss
; CHECK-NEXT: movl %ebx, %esp
; CHECK-NEXT: movw %dx, %fs
; CHECK-NEXT: addl $20, %esp
; CHECK-NEXT: popal
; CHECK: iretl
; CHECK: [[BODY]]:
; CHECK: retl
define void @owned_gate(ptr %state) nounwind #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-interrupt32-stack-top"="gate_stack_top"
  "x86-owned-interrupt32-data-selector"="32"
  "x86-owned-interrupt32-stack-selector"="48"
}
