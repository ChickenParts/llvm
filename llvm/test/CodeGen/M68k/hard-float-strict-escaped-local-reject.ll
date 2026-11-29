; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/arg-store.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/gep.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fp-arg.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/pointer-return.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/aggregate.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/producer-bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/integer-arg.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation
;--- arg-store.ll
declare void @capture(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  store float %x, ptr %p
  call void @capture(ptr %p)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- gep.ll
declare void @capture(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  %q = getelementptr float, ptr %p, i32 0
  call void @capture(ptr %q)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- fp-arg.ll
declare void @capture(ptr, float)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  call void @capture(ptr %p, float %x)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- bundle.ll
declare void @capture(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  call void @capture(ptr %p) [ "deopt"(i32 1) ]
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- pointer-return.ll
declare void @capture(ptr)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define ptr @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  call void @capture(ptr %p)
  %v = load float, ptr %p
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret ptr %p
}
;--- aggregate.ll
declare void @capture(ptr, {float, i32})
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x, {float, i32} %other) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  call void @capture(ptr %p, {float, i32} %other)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- producer-bundle.ll
declare void @capture(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict") [ "deopt"(i32 1) ]
  store float %a, ptr %p
  call void @capture(ptr %p)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
;--- integer-arg.ll
declare void @capture(ptr, i32)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @f(float %x) strictfp {
  %p = alloca float, align 4
  %a = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %a, ptr %p
  call void @capture(ptr %p, i32 1)
  %v = load float, ptr %p
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
