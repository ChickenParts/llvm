; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s

declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
declare double @llvm.experimental.constrained.floor.f64(double, metadata)
define float @mixed_select32(i32 %raw, i32 %op, i1 %choose) strictfp {
; CHECK-LABEL: mixed_select32:
; CHECK: jsr __m68k_strict_roundsf_raw
; CHECK: jsr __m68k_strict_rawsf_to_fp_exact
  %a = bitcast i32 %raw to float
  %b = bitcast i32 %op to float
  %r = call float @llvm.experimental.constrained.ceil.f32(float %b, metadata !"fpexcept.strict")
  %s = select i1 %choose, float %r, float %a
  ret float %s
}
define double @mixed_phi64(i64 %raw, i64 %op, i1 %choose) strictfp {
; CHECK-LABEL: mixed_phi64:
; CHECK: jsr __m68k_strict_rounddf_raw
; CHECK: jsr __m68k_strict_rawdf_to_fp_exact
  %a = bitcast i64 %raw to double
  %b = bitcast i64 %op to double
  %r = call double @llvm.experimental.constrained.floor.f64(double %b, metadata !"fpexcept.strict")
  br i1 %choose, label %one, label %two
one:
  br label %end
two:
  br label %end
end:
  %v = phi double [%r, %one], [%a, %two]
  ret double %v
}

define float @spill32(float %raw, float %op, i1 %choose) strictfp {
; CHECK-LABEL: spill32:
; CHECK-NOT: fmove.
; CHECK: jsr __m68k_strict_roundsf_raw
; CHECK-NOT: fmove.
; CHECK: jsr __m68k_strict_rawsf_to_fp_exact
; CHECK-NOT: fmove.
; CHECK: rts
  %slot = alloca float, align 4
  store float %raw, ptr %slot, align 4
  %loaded = load float, ptr %slot, align 4
  %r = call float @llvm.experimental.constrained.ceil.f32(float %op, metadata !"fpexcept.strict")
  %s = select i1 %choose, float %r, float %loaded
  ret float %s
}
