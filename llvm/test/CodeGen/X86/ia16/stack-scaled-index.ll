; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O1 -verify-machineinstrs -filetype=obj < %s -o /dev/null
;
; A frame index plus a scaled index must be materialized before selecting the
; memory operand: 8086 has neither a SIB byte nor a scale field.

define i16 @stack_index(i16 %i) {
  %array = alloca [5 x i16], align 2, addrspace(2)
  store volatile i16 42, ptr addrspace(2) %array, align 2
  %p = getelementptr [5 x i16], ptr addrspace(2) %array, i16 0, i16 %i
  %value = load volatile i16, ptr addrspace(2) %p, align 2
  ret i16 %value
}

; CHECK-LABEL: stack_index:
; CHECK: addw %ax, %ax
; CHECK-NEXT: leaw -12(%bp), %bx
; CHECK-NEXT: addw %ax, %bx
; CHECK-NOT: ,2)
; CHECK: movw %ss:(%bx), %ax

; A negative index must be negated before materialization clears IndexReg.
; Otherwise the final address selector attempts to negate a null DAG operand.
define i16 @negative_index(ptr addrspace(2) %base, i16 %i) {
  %negative = sub i16 0, %i
  %p = getelementptr i16, ptr addrspace(2) %base, i16 %negative
  %value = load i16, ptr addrspace(2) %p, align 2
  ret i16 %value
}
