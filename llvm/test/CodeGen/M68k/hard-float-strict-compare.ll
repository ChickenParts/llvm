; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)

define i1 @quiet_less(double %a, double %b) strictfp {
; CHECK-LABEL: quiet_less:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret i1 %r
}

define void @signaling_less_unused(double %a, double %b) strictfp {
; CHECK-LABEL: signaling_less_unused:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret void
}

declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @shared_strict_user(double %a, double %b) strictfp {
; CHECK-LABEL: shared_strict_user:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
  %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  %c = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  %z = zext i1 %c to i32
  %r = add i32 %x, %z
  ret i32 %r
}
