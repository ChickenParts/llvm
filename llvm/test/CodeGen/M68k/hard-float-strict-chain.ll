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
