; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
define void @unused(i32 %x) strictfp {
; CHECK-LABEL: unused:
; CHECK: jsr __m68k_strict_floatunsisf
  %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
define double @signed_double(i32 %x) strictfp {
; CHECK-LABEL: signed_double:
; CHECK: jsr __m68k_strict_floatsidf
  %r = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}
