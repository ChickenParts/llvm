; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ordinary.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/escaped.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
;--- ordinary.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x, i1 %c) strictfp {
  %p = alloca float, align 4
  %o = fadd float %x, 1.0
  %v = select i1 %c, float %x, float %o
  store float %v, ptr %p
  %w = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %w, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- escaped.ll
declare void @escape(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x, i1 %c) strictfp {
  %p = alloca float, align 4
  %n = fneg float %x
  %v = select i1 %c, float %x, float %n
  store float %v, ptr %p
  call void @escape(ptr %p)
  %w = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %w, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
