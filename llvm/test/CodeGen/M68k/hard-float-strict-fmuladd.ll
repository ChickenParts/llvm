; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.fmuladd.f32(float, float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fmuladd.f64(double, double, double, metadata, metadata)

define i32 @fmuladd_sf_bits(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fmuladd_sf_bits:
; CHECK: move.l #5,
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_raw
; CHECK: move.l #5,
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: __m68k_strict_fmasf_raw
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fmuladd.f32(float %a, float %b, float %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i64 @fmuladd_df_bits(double %a, double %b, double %c) strictfp {
; CHECK-LABEL: fmuladd_df_bits:
; CHECK: move.l #3,
; CHECK: jsr {{.*}}__m68k_strict_muldivdf_raw
; CHECK: move.l #3,
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: __m68k_strict_fmadf_raw
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fmuladd.f64(double %a, double %b, double %c, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}
