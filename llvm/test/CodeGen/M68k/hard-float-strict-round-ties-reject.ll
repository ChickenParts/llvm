; RUN: split-file %s %t
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ignore.ll -o /dev/null
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extended.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/lround.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
; MAYTRAP-LABEL: f:
; MAYTRAP: jsr __m68k_strict_roundsf_raw
;--- maytrap.ll
declare float @llvm.experimental.constrained.round.f32(float, metadata)
define i32 @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.round.f32(float %a, metadata !"fpexcept.maytrap")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
;--- ignore.ll
declare double @llvm.experimental.constrained.roundeven.f64(double, metadata)
define double @f(double %a) strictfp {
  %r = call double @llvm.experimental.constrained.roundeven.f64(double %a, metadata !"fpexcept.ignore")
  ret double %r
}
;--- vector.ll
declare <2 x float> @llvm.experimental.constrained.round.v2f32(<2 x float>, metadata)
define <2 x float> @f(<2 x float> %a) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.round.v2f32(<2 x float> %a, metadata !"fpexcept.strict")
  ret <2 x float> %r
}
;--- extended.ll
declare x86_fp80 @llvm.experimental.constrained.roundeven.f80(x86_fp80, metadata)
define x86_fp80 @f(x86_fp80 %a) strictfp {
  %r = call x86_fp80 @llvm.experimental.constrained.roundeven.f80(x86_fp80 %a, metadata !"fpexcept.strict")
  ret x86_fp80 %r
}
;--- bundle.ll
declare float @llvm.experimental.constrained.round.f32(float, metadata)
define float @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.round.f32(float %a, metadata !"fpexcept.strict") [ "deopt"(i32 1) ]
  ret float %r
}
;--- lround.ll
declare i32 @llvm.experimental.constrained.lround.i32.f32(float, metadata)
define i32 @f(float %a) strictfp {
  %r = call i32 @llvm.experimental.constrained.lround.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %r
}
