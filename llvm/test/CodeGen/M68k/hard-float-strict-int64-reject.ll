; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/non-c-call.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/unowned-input.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/wide-result.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

;--- non-c-call.ll
declare float @llvm.experimental.constrained.uitofp.f32.i64(i64, metadata, metadata)
declare fastcc void @unsupported(float)
define void @non_c_call(i64 %value) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call fastcc void @unsupported(float %f)
  ret void
}

;--- unowned-input.ll
declare i64 @llvm.experimental.constrained.fptosi.i64.f64(double, metadata)
define i64 @unowned_input(double %value) strictfp {
  %f = fadd double %value, 1.0
  %r = call i64 @llvm.experimental.constrained.fptosi.i64.f64(double %f, metadata !"fpexcept.strict")
  ret i64 %r
}

;--- wide-result.ll
declare i128 @llvm.experimental.constrained.fptosi.i128.f64(double, metadata)
define i128 @wide_result(double %value) strictfp {
  %r = call i128 @llvm.experimental.constrained.fptosi.i128.f64(double %value, metadata !"fpexcept.strict")
  ret i128 %r
}
