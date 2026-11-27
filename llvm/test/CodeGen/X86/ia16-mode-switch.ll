; REQUIRES: x86-registered-target
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -verify-machineinstrs < %s | FileCheck %s
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=8086 < %s 2>&1 | FileCheck %s --check-prefix=OLD

declare void @llvm.x86.ia16.sgdt(ptr)
declare void @llvm.x86.ia16.mode.switch(ptr addrspace(2), i16 immarg)

define void @table(ptr %p) {
  call void @llvm.x86.ia16.sgdt(ptr %p)
  ret void
}
; CHECK-LABEL: table:
; CHECK: sgdtl

define void @switch(ptr addrspace(2) %frame) {
  call void @llvm.x86.ia16.mode.switch(ptr addrspace(2) %frame, i16 1)
  call void @llvm.x86.ia16.mode.switch(ptr addrspace(2) %frame, i16 0)
  ret void
}
; CHECK-LABEL: switch:
; CHECK: movl %cr0, %eax
; CHECK-NEXT: orl $1, %eax
; CHECK-NEXT: movl %eax, %cr0
; CHECK-NEXT: ljmpw
; CHECK: movl %cr0, %eax
; CHECK-NEXT: andl $-2, %eax
; CHECK-NEXT: movl %eax, %cr0
; CHECK-NEXT: ljmpw
; OLD: Cannot select
