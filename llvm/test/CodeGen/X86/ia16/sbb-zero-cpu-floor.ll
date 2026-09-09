; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s --implicit-check-not=xorl --implicit-check-not=sbbl --implicit-check-not={{%e[a-z]+}}
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
;
; SBB carry materialization must not widen narrow results to GR32 in IA-16.
; Reduced from the C23 CONFIG.SYS reader's `flags & 1 ? -1 : count != 0`.

define i16 @read_result(i16 %flags, i16 %count) minsize nounwind {
; CHECK-LABEL: read_result:
; CHECK: sbbw
; CHECK: retw
  %bit = and i16 %flags, 1
  %clear = icmp eq i16 %bit, 0
  %nonzero = icmp ne i16 %count, 0
  %value = zext i1 %nonzero to i16
  %result = select i1 %clear, i16 %value, i16 -1
  ret i16 %result
}

define i8 @byte_carry_mask(i8 %a, i8 %b) nounwind {
; CHECK-LABEL: byte_carry_mask:
; CHECK: sbbw
; CHECK: retw
  %carry = icmp ult i8 %a, %b
  %mask = sext i1 %carry to i8
  ret i8 %mask
}

define i16 @word_carry_mask(i16 %a, i16 %b) nounwind {
; CHECK-LABEL: word_carry_mask:
; CHECK: sbbw
; CHECK: retw
  %carry = icmp ult i16 %a, %b
  %mask = sext i1 %carry to i16
  ret i16 %mask
}

define i32 @wide_borrow(i16 %a, i16 %b) nounwind {
; CHECK-LABEL: wide_borrow:
; CHECK: sbbw
; CHECK: retw
  %wide_a = zext i16 %a to i32
  %wide_b = zext i16 %b to i32
  %result = sub i32 %wide_a, %wide_b
  ret i32 %result
}
