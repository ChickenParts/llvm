; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -filetype=obj < %s -o %t.obj
; CHECK-LABEL: divide:
; CHECK-NOT: %edx
; CHECK: movw $0, %dx
; CHECK: divw
; CHECK: retw
define i16 @divide(i16 %x, i16 %y) minsize {
 %q = udiv i16 %x, %y
 ret i16 %q
}
