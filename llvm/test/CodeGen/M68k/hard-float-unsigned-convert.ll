; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

define double @u32_to_double(i32 %x) {
; CHECK-LABEL: u32_to_double:
; CHECK-NOT: __floatunsidf
; CHECK: fmove.l
; CHECK: rts
  %r = uitofp i32 %x to double
  ret double %r
}

define float @u32_to_float(i32 %x) {
; CHECK-LABEL: u32_to_float:
; CHECK-NOT: __floatunsisf
; CHECK: fmove.l
; CHECK: rts
  %r = uitofp i32 %x to float
  ret float %r
}
