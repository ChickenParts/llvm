; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR

declare float @llvm.experimental.constrained.minimum.f32(float, float, metadata)
define i32 @minimum32_bits(i32 %a, i32 %b) strictfp {
; CHECK-LABEL: minimum32_bits:
; CHECK: jsr __m68k_strict_minmaxsf_raw
; IR-LABEL: define {{.*}} @minimum32_bits(
; IR: call {{.*}} @__m68k_strict_minmaxsf_raw(i32 {{.*}}, i32 {{.*}}, i32 2)
  %x = bitcast i32 %a to float
  %y = bitcast i32 %b to float
  %r = call float @llvm.experimental.constrained.minimum.f32(float %x, float %y, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}

declare double @llvm.experimental.constrained.minimum.f64(double, double, metadata)
define i64 @minimum64_bits(i64 %a, i64 %b) strictfp {
; CHECK-LABEL: minimum64_bits:
; CHECK: jsr __m68k_strict_minmaxdf_raw
; IR-LABEL: define {{.*}} @minimum64_bits(
; IR: call {{.*}} @__m68k_strict_minmaxdf_raw(i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 2)
  %x = bitcast i64 %a to double
  %y = bitcast i64 %b to double
  %r = call double @llvm.experimental.constrained.minimum.f64(double %x, double %y, metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}

declare float @llvm.experimental.constrained.maximum.f32(float, float, metadata)
define i32 @maximum32_bits(i32 %a, i32 %b) strictfp {
; CHECK-LABEL: maximum32_bits:
; CHECK: jsr __m68k_strict_minmaxsf_raw
; IR-LABEL: define {{.*}} @maximum32_bits(
; IR: call {{.*}} @__m68k_strict_minmaxsf_raw(i32 {{.*}}, i32 {{.*}}, i32 3)
  %x = bitcast i32 %a to float
  %y = bitcast i32 %b to float
  %r = call float @llvm.experimental.constrained.maximum.f32(float %x, float %y, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}

declare double @llvm.experimental.constrained.maximum.f64(double, double, metadata)
define i64 @maximum64_bits(i64 %a, i64 %b) strictfp {
; CHECK-LABEL: maximum64_bits:
; CHECK: jsr __m68k_strict_minmaxdf_raw
; IR-LABEL: define {{.*}} @maximum64_bits(
; IR: call {{.*}} @__m68k_strict_minmaxdf_raw(i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 {{.*}}, i32 3)
  %x = bitcast i64 %a to double
  %y = bitcast i64 %b to double
  %r = call double @llvm.experimental.constrained.maximum.f64(double %x, double %y, metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}
