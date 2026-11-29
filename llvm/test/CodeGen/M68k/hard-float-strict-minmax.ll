; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR

declare float @llvm.experimental.constrained.minnum.f32(float, float, metadata)
declare double @llvm.experimental.constrained.maxnum.f64(double, double, metadata)

define i32 @min32_bits(i32 %a, i32 %b) strictfp {
; CHECK-LABEL: min32_bits:
; CHECK: jsr __m68k_strict_minmaxsf_raw
; IR-LABEL: define {{.*}} @min32_bits(
; IR: call {{.*}} @__m68k_strict_minmaxsf_raw(i32 {{.*}}, i32 {{.*}}, i32 0)
  %x = bitcast i32 %a to float
  %y = bitcast i32 %b to float
  %r = call float @llvm.experimental.constrained.minnum.f32(float %x, float %y, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}

define i64 @max64_bits(i64 %a, i64 %b) strictfp {
; CHECK-LABEL: max64_bits:
; CHECK: jsr __m68k_strict_minmaxdf_raw
; IR-LABEL: define {{.*}} @max64_bits(
; IR: call {{.*}} @__m68k_strict_minmaxdf_raw(i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 1)
  %x = bitcast i64 %a to double
  %y = bitcast i64 %b to double
  %r = call double @llvm.experimental.constrained.maxnum.f64(double %x, double %y, metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}

declare float @llvm.experimental.constrained.maxnum.f32(float, float, metadata)
declare double @llvm.experimental.constrained.minnum.f64(double, double, metadata)
define float @max32_return(float %a, float %b) strictfp {
; CHECK-LABEL: max32_return:
; CHECK: jsr __m68k_strict_minmaxsf_raw
; CHECK: jsr __m68k_strict_rawsf_to_fp
  %r = call float @llvm.experimental.constrained.maxnum.f32(float %a, float %b, metadata !"fpexcept.strict")
  ret float %r
}
define double @min64_return(double %a, double %b) strictfp {
; CHECK-LABEL: min64_return:
; CHECK: jsr __m68k_strict_minmaxdf_raw
; CHECK: jsr __m68k_strict_rawdf_to_fp
  %r = call double @llvm.experimental.constrained.minnum.f64(double %a, double %b, metadata !"fpexcept.strict")
  ret double %r
}
define void @unused(float %a, float %b) strictfp {
; CHECK-LABEL: unused:
; CHECK: jsr __m68k_strict_minmaxsf_raw
  %r = call float @llvm.experimental.constrained.minnum.f32(float %a, float %b, metadata !"fpexcept.strict")
  ret void
}
