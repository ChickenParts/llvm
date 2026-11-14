; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare void @observer()
define i64 @result_bits(double %a, double %b) strictfp {
; CHECK-LABEL: result_bits:
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}observer
; CHECK-NOT: fmove
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observer()
  %i = bitcast double %r to i64
  ret i64 %i
}
define void @result_store(double %a, double %b, ptr %out) strictfp {
; CHECK-LABEL: result_store:
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store double %r, ptr %out
  ret void
}
