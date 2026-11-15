; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare float @llvm.fabs.f32(float)
declare double @llvm.fabs.f64(double)
declare float @llvm.copysign.f32(float, float)
declare double @llvm.copysign.f64(double, double)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare void @take(float)

define i32 @negative32(float %v) strictfp {
; CHECK-LABEL: negative32:
; CHECK-NOT: fmove.
; CHECK-NOT: fneg
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %n = fneg float %v
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %n, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @absolute64(double %v, ptr %out) strictfp {
; CHECK-LABEL: absolute64:
; CHECK-NOT: fmove.
; CHECK-NOT: fabs
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %a = call double @llvm.fabs.f64(double %v)
  store double %a, ptr %out, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @copy_sign32(float %v, float %sign) strictfp {
; CHECK-LABEL: copy_sign32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %c = call float @llvm.copysign.f32(float %v, float %sign)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %c, metadata !"fpexcept.strict")
  ret i32 %r
}

; Follow both sign-operation producers and users so a sibling transform sent
; to a C call cannot escape raw argument ownership.
define void @forward_sign_call(i32 %v) strictfp {
; CHECK-LABEL: forward_sign_call:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}take
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %n = fneg float %f
  %a = call float @llvm.fabs.f32(float %n)
  call void @take(float %a)
  ret void
}

define i32 @neg64(double %v, double %sign) strictfp {
; CHECK-LABEL: neg64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %t = fneg double %v
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %t, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @abs32(float %v, float %sign) strictfp {
; CHECK-LABEL: abs32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %t = call float @llvm.fabs.f32(float %v)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %t, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @copy64(double %v, double %sign) strictfp {
; CHECK-LABEL: copy64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %t = call double @llvm.copysign.f64(double %v, double %sign)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %t, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @forward_sign_source(float %magnitude, float %sign) strictfp {
; CHECK-LABEL: forward_sign_source:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}take
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %c = call float @llvm.copysign.f32(float %magnitude, float %sign)
  call void @take(float %c)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %sign, metadata !"fpexcept.strict")
  ret i32 %r
}
