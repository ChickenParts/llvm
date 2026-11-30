; RUN: llc -mtriple=i386-unknown-linux-elf -relocation-model=static \
; RUN:   -verify-machineinstrs -o - %s | FileCheck %s

; The CPU error-code frame is captured on the client stack before the entry
; switches segments and stack. The C ABI arguments are (state, error_code).
; CHECK-LABEL: exception_gate:
; CHECK: pushal
; CHECK: movl %esp, %ebx
; CHECK: movw %bp, %fs
; CHECK: movl $32, %eax
; CHECK: movw %ax, %ds
; CHECK: movw %ax, %es
; CHECK: movl $48, %eax
; CHECK: movw %ax, %ss
; CHECK-NEXT: movl $exception_stack_top, %esp
; CHECK: movl %fs:56(%ebx), %eax
; CHECK: movl %eax, %ds:52(%edi)
; CHECK: movzwl %fs:60(%ebx), %eax
; CHECK: movl %fs:64(%ebx), %eax
; CHECK: movl %edi, {{.*}}(%esp)
; CHECK: movl %fs:52(%ebx), %eax
; CHECK: movl %eax, {{.*}}4(%esp)
; CHECK: movw %ax, %fs
; CHECK: movw %ax, %gs
; CHECK: cld
; CHECK: calll [[BODY:.Ltmp[0-9]+]]
; CHECK: movl {{%ds:}}52(%edi), %eax
; CHECK: movl %eax, %fs:56(%ebx)
; CHECK: movl {{%ds:}}60(%edi), %eax
; CHECK: andl $2261, %eax
; CHECK: movl %fs:64(%ebx), %edx
; CHECK: andl $-2262, %edx
; CHECK: orl %eax, %edx
; CHECK: movl %edx, %fs:64(%ebx)
; CHECK: movw %ax, %ss
; CHECK-NEXT: movl %ebx, %esp
; CHECK: addl $20, %esp
; CHECK-NEXT: popal
; CHECK-NEXT: addl $4, %esp
; CHECK: iretl
; CHECK: [[BODY]]:
; CHECK: retl
define void @exception_gate(ptr %state, i32 %error_code) nounwind #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-exception32-stack-top"="exception_stack_top"
  "x86-owned-exception32-data-selector"="32"
  "x86-owned-exception32-stack-selector"="48"
}

