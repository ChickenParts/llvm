; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -verify-machineinstrs -o - %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=large -verify-machineinstrs -filetype=obj -o %t.o %s
;
; Far default data pointers do not change the width of stack addresses.
; Incoming arguments and outgoing argument stores must use the A2 stack type.
target datalayout = "e-m:e-P1-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
target triple = "ia16-none-elf"

declare i16 @callee(i16, i16) addrspace(5)

define i16 @add(i16 %a, i16 %b) addrspace(5) {
; CHECK-LABEL: add:
; CHECK-DAG: 4(%bp)
; CHECK-DAG: 6(%bp)
; CHECK: retw
  %sum = add i16 %a, %b
  ret i16 %sum
}

define i16 @forward(i16 %a, i16 %b) addrspace(5) {
; CHECK-LABEL: forward:
; CHECK: callw callee
; CHECK: retw
  %result = call addrspace(5) i16 @callee(i16 %a, i16 %b)
  ret i16 %result
}

; The value loaded from a stack slot can still be a full 16:16 pointer.
define ptr @identity(ptr %p) addrspace(5) {
; CHECK-LABEL: identity:
; CHECK-DAG: movw 4(%bp), %ax
; CHECK-DAG: movw 6(%bp), %dx
; CHECK: retw
  ret ptr %p
}
