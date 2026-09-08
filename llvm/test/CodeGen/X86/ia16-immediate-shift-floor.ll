; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -filetype=obj < %s -o %t.obj
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 < %s | FileCheck %s --check-prefix=I186
; RUN: echo 'shlw $1, %ax' | llvm-mc -triple=ia16-none-elf -mcpu=8086 -show-encoding | FileCheck %s --check-prefix=ONE
; ONE: encoding: [0xd1,0xe0]
;
; The immediate-count shift and rotate forms were introduced on the 80186.
; 8086 selection must use single-bit or CL-count forms, including folded stores.
; I186-LABEL: shift:
; I186: shlw $2,
define i16 @shift(i16 %x) { %r = shl i16 %x, 2
 ret i16 %r }
define i16 @right(i16 %x) { %r = lshr i16 %x, 3
 ret i16 %r }
define i16 @signed_right(i16 %x) { %r = ashr i16 %x, 4
 ret i16 %r }
define i8 @byte_shift(i8 %x) { %r = shl i8 %x, 2
 ret i8 %r }
define void @memory_shift(ptr %p) {
 %x = load i16, ptr %p
 %r = shl i16 %x, 2
 store i16 %r, ptr %p
 ret void
}
define i16 @rotate(i16 %x) {
 %r = call i16 @llvm.fshl.i16(i16 %x, i16 %x, i16 3)
 ret i16 %r
}
declare i16 @llvm.fshl.i16(i16, i16, i16)
