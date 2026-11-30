; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -o - %s | FileCheck %s

declare void @llvm.x86.ia16.context.transfer32(ptr addrspace(2)) noreturn

define void @transfer(ptr addrspace(2) %context) {
; CHECK-LABEL: transfer:
; CHECK: cli
; CHECK: movw {{.*}}, %ss
; CHECK-NEXT: movl {{.*}}, %esp
; CHECK: iretl
  call void @llvm.x86.ia16.context.transfer32(ptr addrspace(2) %context)
  unreachable
}
