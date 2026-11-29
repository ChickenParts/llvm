; RUN: split-file %s %t
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MIN
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MIN
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ignore.ll -o /dev/null
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector.ll 2>&1 | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maximum.ll | FileCheck %s --check-prefix=MAX
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maximum.ll | FileCheck %s --check-prefix=MAX
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/minimum-vector.ll 2>&1 | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/minimum-ignore.ll -o /dev/null
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/mixed.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
; MIN-LABEL: f:
; MIN: jsr __m68k_strict_minmaxsf_raw
; MAX-LABEL: f:
; MAX: jsr __m68k_strict_maximumsf_raw
;--- maytrap.ll
declare float @llvm.experimental.constrained.minnum.f32(float, float, metadata)
define i32 @f(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.minnum.f32(float %a, float %b, metadata !"fpexcept.maytrap")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
;--- ignore.ll
declare double @llvm.experimental.constrained.maxnum.f64(double, double, metadata)
define double @f(double %a, double %b) strictfp {
  %r = call double @llvm.experimental.constrained.maxnum.f64(double %a, double %b, metadata !"fpexcept.ignore")
  ret double %r
}
;--- vector.ll
declare <2 x float> @llvm.experimental.constrained.minnum.v2f32(<2 x float>, <2 x float>, metadata)
define <2 x float> @f(<2 x float> %a, <2 x float> %b) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.minnum.v2f32(<2 x float> %a, <2 x float> %b, metadata !"fpexcept.strict")
  ret <2 x float> %r
}
;--- maximum.ll
declare float @llvm.experimental.constrained.maximum.f32(float, float, metadata)
define i32 @f(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.maximum.f32(float %a, float %b, metadata !"fpexcept.maytrap")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
;--- mixed.ll
declare float @llvm.experimental.constrained.minnum.f32(float, float, metadata)
define i32 @f(float %a, float %b) strictfp {
  %v = fadd float %a, %b
  %r = call float @llvm.experimental.constrained.minnum.f32(float %v, float %b, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}
;--- minimum-vector.ll
declare <2 x float> @llvm.experimental.constrained.minimum.v2f32(<2 x float>, <2 x float>, metadata)
define <2 x float> @f(<2 x float> %a, <2 x float> %b) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.minimum.v2f32(<2 x float> %a, <2 x float> %b, metadata !"fpexcept.strict")
  ret <2 x float> %r
}
;--- minimum-ignore.ll
declare double @llvm.experimental.constrained.minimum.f64(double, double, metadata)
define double @f(double %a, double %b) strictfp {
  %r = call double @llvm.experimental.constrained.minimum.f64(double %a, double %b, metadata !"fpexcept.ignore")
  ret double %r
}
;--- bundle.ll
declare float @llvm.experimental.constrained.minnum.f32(float, float, metadata)
define float @f(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.minnum.f32(float %a, float %b, metadata !"fpexcept.strict") [ "deopt"(i32 1) ]
  ret float %r
}
