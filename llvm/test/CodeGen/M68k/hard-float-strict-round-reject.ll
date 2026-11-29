; RUN: split-file %s %t
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ignore.ll -o /dev/null
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap_vector.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/mixed.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/invalid.ll 2>&1 | FileCheck %s --check-prefix=INVALID
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extended.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/spill.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
; MAYTRAP-LABEL: f:
; MAYTRAP: jsr __m68k_strict_roundsf_raw
; INVALID: invalid rounding mode argument

;--- maytrap.ll
declare float @llvm.experimental.constrained.rint.f32(float, metadata, metadata)
define i32 @f(float %a) strictfp {
  %r = call float @llvm.experimental.constrained.rint.f32(float %a, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
;--- maytrap_vector.ll
declare <2 x float> @llvm.experimental.constrained.floor.v2f32(<2 x float>, metadata)
define <2 x float> @f(<2 x float> %a) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.floor.v2f32(<2 x float> %a, metadata !"fpexcept.maytrap")
  ret <2 x float> %r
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
;--- extended.ll
declare x86_fp80 @llvm.experimental.constrained.ceil.f80(x86_fp80, metadata)
define x86_fp80 @f(x86_fp80 %a) strictfp {
  %r = call x86_fp80 @llvm.experimental.constrained.ceil.f80(x86_fp80 %a, metadata !"fpexcept.strict")
  ret x86_fp80 %r
}
;--- spill.ll
declare void @escape(ptr)
declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
define float @f(float %a, float %b, i1 %choose) strictfp {
  %slot = alloca float, align 4
  store float %a, ptr %slot
  store float %b, ptr %slot
  call void @escape(ptr %slot)
  %v = load float, ptr %slot
  %r = call float @llvm.experimental.constrained.ceil.f32(float %b, metadata !"fpexcept.strict")
  %out = select i1 %choose, float %r, float %v
  ret float %out
}
