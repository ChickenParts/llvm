; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -filetype=obj < %s -o %t.obj
; Save the borrow condition across the correcting add without a 386 SETcc.
; CHECK-LABEL: elapsed:
; CHECK-NOT: setb
; CHECK: retw
define i32 @elapsed(i32 %now, i32 %start) minsize {
 %borrow = icmp ult i32 %now, %start
 %difference = sub i32 %now, %start
 %corrected = add i32 %difference, 1573040
 %result = select i1 %borrow, i32 %corrected, i32 %difference
 ret i32 %result
}
