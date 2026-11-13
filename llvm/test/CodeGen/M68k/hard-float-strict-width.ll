; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT

declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)

define double @extend(float %x) strictfp {
; HARD-LABEL: extend:
; HARD-NOT: fmove.s
; HARD: jsr __m68k_strict_extsfdf_bits
; NEXT-LABEL: _extend:
; NEXT-NOT: __m68k_strict_extsfdf_bits
; NEXT: rts
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret double %r
}

define void @extend_unused(float %x) strictfp {
; HARD-LABEL: extend_unused:
; HARD-NOT: fmove.s
; HARD: jsr __m68k_strict_extsfdf_bits
; NEXT-LABEL: _extend_unused:
; NEXT-NOT: __m68k_strict_extsfdf_bits
; NEXT: rts
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret void
}

define void @extend_then_convert(float %x) strictfp {
; HARD-LABEL: extend_then_convert:
; HARD-NOT: fmove.s
; HARD: jsr __m68k_strict_extsfdf_bits
; HARD-NOT: fmove.s
; HARD: jsr __m68k_strict_fixsfsi_bits
  %a = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  %b = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret void
}

define double @extend_selected(i1 %c, float %a, float %b) strictfp {
; HARD-LABEL: extend_selected:
; HARD-NOT: fmove.s
; HARD: jsr __m68k_strict_extsfdf_bits
  %x = select i1 %c, float %a, float %b
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret double %r
}
