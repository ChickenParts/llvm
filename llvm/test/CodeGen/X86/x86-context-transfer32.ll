; RUN: llc -mtriple=i386-none-elf -mcpu=i386 -verify-machineinstrs -o - %s | FileCheck %s

declare void @llvm.x86.context.transfer32(ptr) noreturn

define void @transfer(ptr %context) {
; CHECK-LABEL: transfer:
; CHECK: cli
; CHECK: movw {{.*}}, %ss
; CHECK-NEXT: movl {{.*}}, %esp
; CHECK: iretl
  call void @llvm.x86.context.transfer32(ptr %context)
  unreachable
}
