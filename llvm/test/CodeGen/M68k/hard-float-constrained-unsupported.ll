; RUN: split-file %s %t
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi %t/add.ll -o /dev/null
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi %t/convert.ll -o /dev/null
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi %t/compare.ll -o /dev/null
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi %t/dynamic.ll | FileCheck %s --check-prefix=DYNAMIC
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 %t/function-hard.ll -o /dev/null
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu %t/add.ll -o /dev/null
; RUN: llc -mtriple=m68k-apple-nextstep -mcpu=M68040 -mattr=+native-fpu %t/add.ll -o /dev/null
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi %t/ordinary.ll -o /dev/null
; ERR: M68k hard-float cannot safely lower constrained operation
; ERR-NOT: PLEASE submit a bug report
; ERR-NOT: Stack dump
; DYNAMIC-LABEL: dynamic_rounding:
; DYNAMIC: move.l #5, (
; DYNAMIC: jsr __m68k_strict_addsf_bits

;--- add.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @strict_add(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- convert.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @strict_convert(float %a) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %r
}
;--- compare.ll
declare i1 @llvm.experimental.constrained.fcmp.f32(float, float, metadata, metadata)
define i1 @strict_compare(float %a, float %b) strictfp {
  %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"olt", metadata !"fpexcept.strict")
  ret i1 %r
}
;--- dynamic.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @dynamic_rounding(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.ignore")
  ret float %r
}
;--- ordinary.ll
define float @ordinary(float %a, float %b) {
  %r = fadd float %a, %b
  ret float %r
}
;--- function-hard.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @function_hard(float %a, float %b) "target-features"="+hard-float-abi" {
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
