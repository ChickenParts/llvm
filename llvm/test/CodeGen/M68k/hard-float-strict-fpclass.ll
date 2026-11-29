; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare i1 @llvm.is.fpclass.f32(float, i32 immarg)
declare i1 @llvm.is.fpclass.f64(double, i32 immarg)

define i1 @class_f32(float %a, float %b) strictfp {
; CHECK-LABEL: class_f32:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fcmp
; CHECK: rts
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %v = call i1 @llvm.is.fpclass.f32(float %x, i32 3)
  ret i1 %v
}

define i1 @class_f64(double %a, double %b) strictfp {
; CHECK-LABEL: class_f64:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fcmp
; CHECK: rts
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %v = call i1 @llvm.is.fpclass.f64(double %x, i32 541)
  ret i1 %v
}

; Explicit constrained operations can appear without a strictfp function
; attribute. Classification still must not use a floating-point comparison.
define i1 @class_without_strictfp(float %a, float %b) {
; CHECK-LABEL: class_without_strictfp:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fcmp
; CHECK: rts
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %v = call i1 @llvm.is.fpclass.f32(float %x, i32 3)
  ret i1 %v
}
