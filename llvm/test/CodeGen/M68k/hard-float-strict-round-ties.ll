; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR

declare float @llvm.experimental.constrained.round.f32(float, metadata)
declare double @llvm.experimental.constrained.round.f64(double, metadata)
declare float @llvm.experimental.constrained.roundeven.f32(float, metadata)
declare double @llvm.experimental.constrained.roundeven.f64(double, metadata)
define i32 @round32_bits(i32 %a) strictfp {
; CHECK-LABEL: round32_bits:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define {{.*}} @round32_bits(
; IR: call {{.*}} @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 5, i32 0)
  %x = bitcast i32 %a to float
  %r = call float @llvm.experimental.constrained.round.f32(float %x, metadata !"fpexcept.strict")
  %v = bitcast float %r to i32
  ret i32 %v
}
define i64 @round64_bits(i64 %a) strictfp {
; CHECK-LABEL: round64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
; IR-LABEL: define {{.*}} @round64_bits(
; IR: call {{.*}} @__m68k_strict_rounddf_raw(i32 {{.*}}, i32 {{.*}}, i32 5, i32 0)
  %x = bitcast i64 %a to double
  %r = call double @llvm.experimental.constrained.round.f64(double %x, metadata !"fpexcept.strict")
  %v = bitcast double %r to i64
  ret i64 %v
}
define i32 @roundeven32_bits(i32 %a) strictfp {
; CHECK-LABEL: roundeven32_bits:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define {{.*}} @roundeven32_bits(
; IR: call {{.*}} @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 6, i32 0)
  %x = bitcast i32 %a to float
  %r = call float @llvm.experimental.constrained.roundeven.f32(float %x, metadata !"fpexcept.strict")
  %v = bitcast float %r to i32
  ret i32 %v
}
define i64 @roundeven64_bits(i64 %a) strictfp {
; CHECK-LABEL: roundeven64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
; IR-LABEL: define {{.*}} @roundeven64_bits(
; IR: call {{.*}} @__m68k_strict_rounddf_raw(i32 {{.*}}, i32 {{.*}}, i32 6, i32 0)
  %x = bitcast i64 %a to double
  %r = call double @llvm.experimental.constrained.roundeven.f64(double %x, metadata !"fpexcept.strict")
  %v = bitcast double %r to i64
  ret i64 %v
}
