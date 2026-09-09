; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 -filetype=obj < %s -o /dev/null
;
; The hidden stack pointer remains near even when default data pointers are
; far. Return it in AX, never EAX. Explicit far sret pointers return DX:AX.

%pair = type { i16, i16 }

define void @near_result(ptr addrspace(2) sret(%pair) %result) {
  store i16 42, ptr addrspace(2) %result, align 2
  ret void
}

; CHECK-LABEL: near_result:
; CHECK: movw 4(%bp), %bx
; CHECK-NEXT: movw %bx, %ax
; CHECK: movw $42,
; CHECK: retw

define void @far_result(ptr addrspace(3) sret(%pair) %result) {
  ret void
}

; CHECK-LABEL: far_result:
; CHECK: movw 4(%bp), %ax
; CHECK: movw 6(%bp), %dx
; CHECK: retw
