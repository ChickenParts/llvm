; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)

define i32 @chain(float %a, float %b) strictfp {
; CHECK-LABEL: chain:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define float @escape(float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: escape:
; CHECK-NOT: __m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %x
}

declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare float @llvm.experimental.constrained.fptrunc.f32.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.fmul.f32(float, float, metadata, metadata)
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)

define i32 @chain_double(double %a, double %b) strictfp {
; CHECK-LABEL: chain_double:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK: jsr {{.*}}__m68k_strict_sqrtdf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call double @llvm.experimental.constrained.sqrt.f64(double %x, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %y, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @chain_width(float %a) strictfp {
; CHECK-LABEL: chain_width:
; CHECK: jsr {{.*}}__m68k_strict_extsfdf_raw
; CHECK: jsr {{.*}}__m68k_strict_truncdfsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call double @llvm.experimental.constrained.fpext.f64.f32(float %a, metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @chain_muldiv(float %a, float %b) strictfp {
; CHECK-LABEL: chain_muldiv:
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_raw
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.fdiv.f32(float %x, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}
