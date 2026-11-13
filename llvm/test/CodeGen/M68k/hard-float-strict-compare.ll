; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)

define i1 @quiet_less(double %a, double %b) strictfp {
; CHECK-LABEL: quiet_less:
; CHECK: jsr {{.*}}__m68k_cmpdf2
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret i1 %r
}

define void @signaling_less_unused(double %a, double %b) strictfp {
; CHECK-LABEL: signaling_less_unused:
; CHECK: jsr {{.*}}__m68k_cmpsdf2
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret void
}
