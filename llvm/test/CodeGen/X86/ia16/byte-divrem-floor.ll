; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
; RUN: llc -mtriple=ia16-pc-none-elf -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s --implicit-check-not=movz --implicit-check-not=movs
; ChickenDOS VER hit the 32-bit AH extraction path when formatting decimal bytes.
; CHECK-NOT: movz
; CHECK-NOT: movs
; CHECK-NOT: %e{{[a-z]+}}
; CHECK-LABEL: remainder:
; CHECK: divb
; CHECK: movb %ah,
; CHECK: retw
; CHECK-NOT: movz
; CHECK-NOT: movs
; CHECK-NOT: %e{{[a-z]+}}
define i8 @remainder(i8 %x, i8 %y) minsize optsize {
  %r = urem i8 %x, %y
  ret i8 %r
}
; CHECK-LABEL: signed_remainder:
; CHECK: cbtw
; CHECK: idivb
; CHECK: movb %ah,
; CHECK: retw
; CHECK-NOT: movz
; CHECK-NOT: movs
; CHECK-NOT: %e{{[a-z]+}}
define i8 @signed_remainder(i8 %x, i8 %y) minsize optsize {
  %r = srem i8 %x, %y
  ret i8 %r
}
; CHECK-LABEL: both:
; CHECK: divb
; CHECK: retw
define i8 @both(i8 %x, i8 %y, ptr %out) minsize optsize {
  %q = udiv i8 %x, %y
  %r = urem i8 %x, %y
  store i8 %q, ptr %out
  ret i8 %r
}
