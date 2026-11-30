; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR

declare i32 @llvm.experimental.constrained.lrint.i32.f32(float, metadata, metadata)
declare i64 @llvm.experimental.constrained.llrint.i64.f64(double, metadata, metadata)
declare i32 @llvm.experimental.constrained.lround.i32.f64(double, metadata)
declare i64 @llvm.experimental.constrained.llround.i64.f32(float, metadata)

define i32 @lrint32(i32 %bits) strictfp {
; CHECK-LABEL: lrint32:
; CHECK: jsr __m68k_strict_iroundsfsi_raw
; IR-LABEL: define {{.*}} @lrint32(
; IR: call i32 @__m68k_strict_iroundsfsi_raw(i32 {{.*}}, i32 32, i32 0, i32 5)
  %x = bitcast i32 %bits to float
  %r = call i32 @llvm.experimental.constrained.lrint.i32.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret i32 %r
}
define i64 @llrint64(i64 %bits) strictfp {
; CHECK-LABEL: llrint64:
; CHECK: jsr __m68k_strict_irounddfdi_raw
; IR-LABEL: define {{.*}} @llrint64(
; IR: call i64 @__m68k_strict_irounddfdi_raw(i32 {{.*}}, i32 {{.*}}, i32 64, i32 0, i32 1)
  %x = bitcast i64 %bits to double
  %r = call i64 @llvm.experimental.constrained.llrint.i64.f64(double %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
  ret i64 %r
}
define i32 @lround32(i64 %bits) strictfp {
; CHECK-LABEL: lround32:
; CHECK: jsr __m68k_strict_irounddfsi_raw
; IR-LABEL: define {{.*}} @lround32(
; IR: call i32 @__m68k_strict_irounddfsi_raw(i32 {{.*}}, i32 {{.*}}, i32 32, i32 1, i32 0)
  %x = bitcast i64 %bits to double
  %r = call i32 @llvm.experimental.constrained.lround.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i64 @llround64(i32 %bits) strictfp {
; CHECK-LABEL: llround64:
; CHECK: jsr __m68k_strict_iroundsfdi_raw
; IR-LABEL: define {{.*}} @llround64(
; IR: call i64 @__m68k_strict_iroundsfdi_raw(i32 {{.*}}, i32 64, i32 1, i32 0)
  %x = bitcast i32 %bits to float
  %r = call i64 @llvm.experimental.constrained.llround.i64.f32(float %x, metadata !"fpexcept.strict")
  ret i64 %r
}

define void @unused_round(i64 %bits) strictfp {
; CHECK-LABEL: unused_round:
; CHECK: jsr __m68k_strict_irounddfsi_raw
; IR-LABEL: define {{.*}} @unused_round(
; IR: call i32 @__m68k_strict_irounddfsi_raw
  %x = bitcast i64 %bits to double
  %r = call i32 @llvm.experimental.constrained.lround.i32.f64(double %x, metadata !"fpexcept.strict")
  ret void
}
