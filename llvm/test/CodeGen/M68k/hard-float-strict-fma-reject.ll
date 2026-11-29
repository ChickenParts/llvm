; RUN: not llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s 2>&1 | FileCheck %s

declare double @llvm.experimental.constrained.fma.f64(double, double, double, metadata, metadata)

define i64 @fma_df_rejects_arithmetic_input(double %a, double %b, double %c) strictfp {
; CHECK: M68k hard-float cannot safely lower constrained operation llvm.experimental.constrained.fma.f64
  %product = fmul double %a, %b
  %r = call double @llvm.experimental.constrained.fma.f64(double %product, double %b, double %c, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}
