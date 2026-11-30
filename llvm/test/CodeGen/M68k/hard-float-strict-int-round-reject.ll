; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/width.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
;--- width.ll
declare i16 @llvm.experimental.constrained.lround.i16.f32(float, metadata)
define i16 @f(float %a) strictfp {
  %r = call i16 @llvm.experimental.constrained.lround.i16.f32(float %a, metadata !"fpexcept.strict")
  ret i16 %r
}
;--- bundle.ll
declare i32 @llvm.experimental.constrained.lrint.i32.f32(float, metadata, metadata)
define i32 @f(float %a) strictfp {
  %r = call i32 @llvm.experimental.constrained.lrint.i32.f32(float %a, metadata !"round.dynamic", metadata !"fpexcept.strict") [ "deopt"(i32 1) ]
  ret i32 %r
}
