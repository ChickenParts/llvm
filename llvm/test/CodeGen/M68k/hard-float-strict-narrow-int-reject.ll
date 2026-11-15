; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/i33-input.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/i128-input.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/i33-result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/i128-result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector-input.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector-result.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/non-c-escape.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

;--- i33-input.ll
declare float @llvm.experimental.constrained.sitofp.f32.i33(i33, metadata, metadata)
define float @i33_input(i33 %value) strictfp {
  %result = call float @llvm.experimental.constrained.sitofp.f32.i33(i33 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %result
}

;--- i128-input.ll
declare double @llvm.experimental.constrained.uitofp.f64.i128(i128, metadata, metadata)
define double @i128_input(i128 %value) strictfp {
  %result = call double @llvm.experimental.constrained.uitofp.f64.i128(i128 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %result
}

;--- i33-result.ll
declare i33 @llvm.experimental.constrained.fptosi.i33.f32(float, metadata)
define i33 @i33_result(float %value) strictfp {
  %result = call i33 @llvm.experimental.constrained.fptosi.i33.f32(float %value, metadata !"fpexcept.strict")
  ret i33 %result
}

;--- i128-result.ll
declare i128 @llvm.experimental.constrained.fptoui.i128.f64(double, metadata)
define i128 @i128_result(double %value) strictfp {
  %result = call i128 @llvm.experimental.constrained.fptoui.i128.f64(double %value, metadata !"fpexcept.strict")
  ret i128 %result
}

;--- vector-input.ll
declare <2 x float> @llvm.experimental.constrained.sitofp.v2f32.v2i8(<2 x i8>, metadata, metadata)
define <2 x float> @vector_input(<2 x i8> %value) strictfp {
  %result = call <2 x float> @llvm.experimental.constrained.sitofp.v2f32.v2i8(<2 x i8> %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret <2 x float> %result
}

;--- vector-result.ll
declare <2 x i8> @llvm.experimental.constrained.fptosi.v2i8.v2f32(<2 x float>, metadata)
define <2 x i8> @vector_result(<2 x float> %value) strictfp {
  %result = call <2 x i8> @llvm.experimental.constrained.fptosi.v2i8.v2f32(<2 x float> %value, metadata !"fpexcept.strict")
  ret <2 x i8> %result
}

;--- non-c-escape.ll
declare fastcc void @escape(float)
declare float @llvm.experimental.constrained.sitofp.f32.i7(i7, metadata, metadata)
define void @non_c_escape(i7 %value) strictfp {
  %result = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call fastcc void @escape(float %result)
  ret void
}
