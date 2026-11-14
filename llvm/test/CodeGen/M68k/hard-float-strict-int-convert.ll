; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare void @observe()
define void @sequence(i32 %x) strictfp {
; CHECK-LABEL: sequence:
; CHECK: jsr __m68k_strict_floatunsisf
; CHECK: jsr __m68k_strict_floatunsidf
; CHECK: jsr observe
; CHECK: jsr __m68k_strict_floatunsisf
; CHECK: jsr observe
  %a = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %b = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observe()
  %c = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observe()
  ret void
}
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
define float @fixed_nearest(i32 %x) strictfp {
; CHECK-LABEL: fixed_nearest:
; CHECK: jsr __m68k_strict_floatsisf_mode
; NEXT-LABEL: _fixed_nearest:
; NEXT-NOT: __m68k_strict_
; NEXT: rts
  %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
  ret float %r
}
define void @fixed_up_unused(i32 %x) strictfp {
; CHECK-LABEL: fixed_up_unused:
; CHECK: jsr __m68k_strict_floatunsisf_mode
; NEXT-LABEL: _fixed_up_unused:
; NEXT-NOT: __m68k_strict_
; NEXT: rts
  %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
  ret void
}
