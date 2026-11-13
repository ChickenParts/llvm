; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i64 @bits()

define i32 @computed_f32(i32 %x) strictfp {
; CHECK-LABEL: computed_f32:
; CHECK: jsr __m68k_strict_fixsfsi_bits
  %bits = xor i32 %x, 1
  %value = bitcast i32 %bits to float
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %value, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @called_f64() strictfp {
; CHECK-LABEL: called_f64:
; CHECK: jsr bits
; CHECK: jsr __m68k_strict_fixdfsi_bits
  %raw = call i64 @bits()
  %value = bitcast i64 %raw to double
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %value, metadata !"fpexcept.strict")
  ret i32 %r
}
