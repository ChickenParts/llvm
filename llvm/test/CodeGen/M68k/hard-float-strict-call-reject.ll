; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/extra_arithmetic.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fast.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/musttail.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/raw_return.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fast_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/twice_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundled_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector_result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/double_fast_argument.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/escaped_result.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

;--- double_fast_argument.ll
declare fastcc void @consumer(double)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
define void @double_fast_argument(i32 %x) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call fastcc void @consumer(double %f)
  ret void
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


;--- raw_return.ll
declare float @producer()
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define float @raw_return() strictfp {
  %f = call float @producer()
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret float %f
}
;--- fast_result.ll
declare fastcc float @producer()
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @fast_result() strictfp {
  %f = call fastcc float @producer()
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}
;--- twice_result.ll
declare float @producer() returns_twice
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @twice_result() strictfp {
  %f = call float @producer()
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}
;--- bundled_result.ll
declare float @producer()
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @bundled_result() strictfp {
  %f = call float @producer() ["deopt"(i32 0)]
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- vector_result.ll
declare float @producer(<2 x float>)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @vector_result(<2 x float> %x) strictfp {
  %f = call float @producer(<2 x float> %x)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}
;--- escaped_result.ll
declare float @producer()
declare void @escape(ptr)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @escaped_result() strictfp {
  %slot = alloca float, align 4
  %a = call float @producer()
  store float %a, ptr %slot
  call void @escape(ptr %slot)
  %v = load float, ptr %slot
  %r = call float @llvm.experimental.constrained.fadd.f32(float %v, float %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
