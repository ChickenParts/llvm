; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ignore.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/mixed.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/invalid.ll 2>&1 | FileCheck %s --check-prefix=INVALID
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/minimum.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/mixed-return.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extended.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
; INVALID: invalid rounding mode argument

;--- maytrap.ll
declare float @llvm.experimental.constrained.rint.f32(float, metadata, metadata)
define float @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.rint.f32(float %a, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  ret float %r
}
;--- ignore.ll
declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
define float @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.ceil.f32(float %a, metadata !"fpexcept.ignore")
  ret float %r
}
;--- vector.ll
declare <2 x float> @llvm.experimental.constrained.floor.v2f32(<2 x float>, metadata)
define <2 x float> @f(<2 x float> %a) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.floor.v2f32(<2 x float> %a, metadata !"fpexcept.strict")
  ret <2 x float> %r
}
;--- mixed.ll
declare float @llvm.experimental.constrained.trunc.f32(float, metadata)
define i32 @f(float %a, float %b) strictfp {
  %v = fadd float %a, %b
  %r = call float @llvm.experimental.constrained.trunc.f32(float %v, metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
;--- bundle.ll
declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
define float @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.ceil.f32(float %a, metadata !"fpexcept.strict") [ "deopt"(i32 1) ]
  ret float %r
}
;--- invalid.ll
declare float @llvm.experimental.constrained.rint.f32(float, metadata, metadata)
define float @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.rint.f32(float %a, metadata !"round.invalid", metadata !"fpexcept.strict")
  ret float %r
}
;--- minimum.ll
declare float @llvm.experimental.constrained.minimum.f32(float, float, metadata)
define float @f(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.minimum.f32(float %a, float %b, metadata !"fpexcept.strict")
  ret float %r
}
;--- mixed-return.ll
declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
define float @f(float %a, i1 %choose) strictfp {
  %r = call float @llvm.experimental.constrained.ceil.f32(float %a, metadata !"fpexcept.strict")
  %s = select i1 %choose, float %r, float %a
  ret float %s
}
;--- extended.ll
declare x86_fp80 @llvm.experimental.constrained.ceil.f80(x86_fp80, metadata)
define x86_fp80 @f(x86_fp80 %a) strictfp {
  %r = call x86_fp80 @llvm.experimental.constrained.ceil.f80(x86_fp80 %a, metadata !"fpexcept.strict")
  ret x86_fp80 %r
}
