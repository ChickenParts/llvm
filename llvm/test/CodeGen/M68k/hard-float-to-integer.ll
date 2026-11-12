; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

define i32 @double_to_i32(double %x) {
; CHECK-LABEL: double_to_i32:
; CHECK-NOT: __fixdfsi
; CHECK: rts
  %r = fptosi double %x to i32
  ret i32 %r
}

define i32 @float_to_u32(float %x) {
; CHECK-LABEL: float_to_u32:
; CHECK-NOT: __fixunssfsi
; CHECK: rts
  %r = fptoui float %x to i32
  ret i32 %r
}
