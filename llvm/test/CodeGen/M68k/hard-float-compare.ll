; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

define i1 @ordered_less(double %a, double %b) {
; CHECK-LABEL: ordered_less:
; CHECK-NOT: __ltdf2
; CHECK: fcmp.x
; CHECK: fsolt
; CHECK: rts
  %r = fcmp olt double %a, %b
  ret i1 %r
}

define i1 @unordered(float %a, float %b) {
; CHECK-LABEL: unordered:
; CHECK-NOT: __unordsf2
; CHECK: fcmp.x
; CHECK: fsun
; CHECK: rts
  %r = fcmp uno float %a, %b
  ret i1 %r
}
