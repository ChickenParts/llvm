; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT

declare float @llvm.experimental.constrained.fptrunc.f32.f64(double, metadata, metadata)

define float @narrow_dynamic(double %x) strictfp {
; HARD-LABEL: narrow_dynamic:
; HARD-NOT: fmove.d
; HARD: jsr __m68k_strict_truncdfsf_bits
; NEXT-LABEL: _narrow_dynamic:
; NEXT-NOT: __m68k_strict_truncdfsf_bits
; NEXT: rts
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define void @narrow_unused(double %x) strictfp {
; HARD-LABEL: narrow_unused:
; HARD-NOT: fmove.d
; HARD: jsr __m68k_strict_truncdfsf_bits
; NEXT-LABEL: _narrow_unused:
; NEXT-NOT: __m68k_strict_truncdfsf_bits
; NEXT: rts
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  ret void
}

define float @narrow_select(i1 %c, double %a, double %b) strictfp {
; HARD-LABEL: narrow_select:
; HARD-NOT: fmove.d
; HARD: jsr __m68k_strict_truncdfsf_bits
  %x = select i1 %c, double %a, double %b
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
  ret float %r
}
