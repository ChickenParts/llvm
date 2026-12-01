; RUN: llc -mtriple=i386-unknown-none-elf -o - %s | FileCheck %s
; CHECK-LABEL: interrupt16:
; CHECK: pushal
; CHECK: movzwl %sp, %ebx
; CHECK: movl %fs:32(%ebx), %{{[a-z]+}}
; CHECK: movw %ax, %ss
; CHECK-NEXT: movl {{%[a-z]+}}, %esp
; CHECK: addw $20, %sp
; CHECK: popal
; CHECK: iretl
; CHECK-LABEL: exception16:
; CHECK: pushal
; CHECK: movzwl %sp, %ebx
; CHECK: addw $20, %sp
; CHECK: popal
; CHECK: addw $4, %sp
; CHECK: iretl
define void @interrupt16(ptr %s) nounwind #0 { ret void }
define void @exception16(ptr %s, i32 %e) nounwind #1 { ret void }
attributes #0 = { "x86-owned-interrupt32-stack-top"="stack_top" "x86-owned-interrupt32-data-selector"="32" "x86-owned-interrupt32-stack-selector"="40" "x86-owned-interrupt32-stack16" }
attributes #1 = { "x86-owned-exception32-stack-top"="stack_top" "x86-owned-exception32-data-selector"="32" "x86-owned-exception32-stack-selector"="40" "x86-owned-exception32-stack16" }
