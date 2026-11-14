; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/call_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extra_call_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extra_arithmetic.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fast.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/musttail.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/int_extra_call_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/roundtrip_extra_call_result.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

;--- call_result.ll
declare float @producer()
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @call_result() strictfp {
  %f = call float @producer()
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- extra_call_result.ll
declare float @producer()
declare void @consumer(float, float)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @extra_call_result(float %a) strictfp {
  %f = call float @producer()
  call void @consumer(float %a, float %f)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- extra_arithmetic.ll
declare void @consumer(float, float)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @extra_arithmetic(float %a, float %b) strictfp {
  %f = fadd float %b, 1.0
  call void @consumer(float %a, float %f)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- fast.ll
declare fastcc void @consumer(float)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @fast(float %a) strictfp {
  call fastcc void @consumer(float %a)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- bundle.ll
declare void @consumer(float)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @bundle(float %a) strictfp {
  call void @consumer(float %a) ["deopt"(float %a)]
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- musttail.ll
declare i32 @consumer(float)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @musttail(float %a) strictfp {
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  %r = musttail call i32 @consumer(float %a)
  ret i32 %r
}

;--- int_extra_call_result.ll
declare float @producer()
declare void @consumer(float, float)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
define void @int_extra_call_result(i32 %a) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %other = call float @producer()
  call void @consumer(float %f, float %other)
  ret void
}

;--- roundtrip_extra_call_result.ll
declare float @producer()
declare void @consumer(float, float)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
define void @roundtrip_extra_call_result(i32 %a, float %alt, i1 %pick) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %i = bitcast float %f to i32
  %g = bitcast i32 %i to float
  %selected = select i1 %pick, float %g, float %alt
  %other = call float @producer()
  call void @consumer(float %selected, float %other)
  ret void
}
