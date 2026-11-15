; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/raw-return.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/bundle.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/second-source.ll 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/quiet-sign-raw-magnitude.ll 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

;--- raw-return.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define float @raw_return(float %v) strictfp {
  %n = fneg float %v
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %n, metadata !"fpexcept.strict")
  ret float %n
}

;--- bundle.ll
declare double @llvm.fabs.f64(double)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @bundle(double %v) strictfp {
  %a = call double @llvm.fabs.f64(double %v) ["deopt"(i32 1)]
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- second-source.ll
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare float @llvm.copysign.f32(float, float)
declare void @take(float)
define void @second_source(i32 %v, float %sign) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bad = fadd float %sign, 1.0
  %c = call float @llvm.copysign.f32(float %f, float %bad)
  call void @take(float %c)
  ret void
}

;--- quiet-sign-raw-magnitude.ll
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.copysign.f64(double, double)
define double @quiet_sign_raw_magnitude(double %magnitude, i32 %v) strictfp {
  %s = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %c = call double @llvm.copysign.f64(double %magnitude, double %s)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %c, metadata !"fpexcept.strict")
  ret double %c
}
