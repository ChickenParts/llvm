; RUN: split-file %s %t
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/scale.ll | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/scale.ll | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %t/scale.ll | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/wide-exponent.ll 2>&1 | FileCheck %s --check-prefix=WIDE

;--- scale.ll
declare float @llvm.experimental.constrained.ldexp.f32.i32(float, i32, metadata, metadata)
declare double @llvm.experimental.constrained.ldexp.f64.i32(double, i32, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)

define float @scale32(float %x, i32 %e) strictfp {
; CHECK-LABEL: scale32:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}ldexpf
  %r = call float @llvm.experimental.constrained.ldexp.f32.i32(float %x, i32 %e, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define double @scale64(double %x, i32 %e) strictfp {
; CHECK-LABEL: scale64:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}ldexp
  %r = call double @llvm.experimental.constrained.ldexp.f64.i32(double %x, i32 %e, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}
define i32 @chain(float %x, float %y, i32 %e) strictfp {
; CHECK-LABEL: chain:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}ldexpf
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %b = call float @llvm.experimental.constrained.ldexp.f32.i32(float %a, i32 %e, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = bitcast float %b to i32
  ret i32 %r
}

;--- wide-exponent.ll
declare double @llvm.experimental.constrained.ldexp.f64.i64(double, i64, metadata, metadata)

define double @scale_wide(double %x, i64 %e) strictfp {
; WIDE: M68k hard-float cannot safely lower constrained operation llvm.experimental.constrained.ldexp.f64.i64
  %r = call double @llvm.experimental.constrained.ldexp.f64.i64(double %x, i64 %e, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}
