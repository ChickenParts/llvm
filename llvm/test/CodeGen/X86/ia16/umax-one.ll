; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs -o %t.s %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 -verify-machineinstrs -o %t.s %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs -o - %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -O0 -verify-machineinstrs -o %t.s %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -O1 -verify-machineinstrs -o %t.s %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -O2 -verify-machineinstrs -o %t.s %s

; The UMAX(X, 1) lowering uses SUB's carry to increment X when it is zero.
; IA-16 can do the carry-producing operation in a word, but has no legal i32
; result type on 8086. Exercise byte and word operands at both optimization
; levels, and dword lowering on a 386 as well.
declare i8 @llvm.umax.i8(i8, i8)
declare i16 @llvm.umax.i16(i16, i16)
declare i32 @llvm.umax.i32(i32, i32)

define i8 @umax_one_i8(i8 %x) {
; CHECK-LABEL: umax_one_i8:
; CHECK:       cmpb $1,
; CHECK-NEXT:  adcw $0,
  %r = call i8 @llvm.umax.i8(i8 %x, i8 1)
  ret i8 %r
}

define i16 @umax_one_i16(i16 %x) {
; CHECK-LABEL: umax_one_i16:
; CHECK:       cmpw $1,
; CHECK-NEXT:  adcw $0,
  %r = call i16 @llvm.umax.i16(i16 %x, i16 1)
  ret i16 %r
}

define i32 @umax_one_i32(i32 %x) {
; CHECK-LABEL: umax_one_i32:
; CHECK:       cmpw $1,
; CHECK:       adcw $0,
; CHECK:       testw %{{[a-z]+}}, %{{[a-z]+}}
; CHECK-NEXT:  jne
; CHECK:       movw %{{[a-z]+}}, %{{[a-z]+}}
  %r = call i32 @llvm.umax.i32(i32 %x, i32 1)
  ret i32 %r
}
