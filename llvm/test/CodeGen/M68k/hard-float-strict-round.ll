; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR
; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.ceil.f32(float, metadata)
declare double @llvm.experimental.constrained.ceil.f64(double, metadata)
declare float @llvm.experimental.constrained.floor.f32(float, metadata)
declare double @llvm.experimental.constrained.trunc.f64(double, metadata)
declare double @llvm.experimental.constrained.nearbyint.f64(double, metadata, metadata)
declare double @llvm.experimental.constrained.floor.f64(double, metadata)
declare float @llvm.experimental.constrained.trunc.f32(float, metadata)
declare float @llvm.experimental.constrained.rint.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.rint.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.nearbyint.f32(float, metadata, metadata)

define i32 @ceil32(float %x) strictfp {
; IR-LABEL: define {{.*}} @ceil32(
; IR: call {{.*}} @__m68k_strict_round{{.*}}_raw(i32 {{.*}}, i32 0, i32 0)
; CHECK-LABEL: ceil32:
; CHECK: jsr __m68k_strict_roundsf_raw
  %r = call float @llvm.experimental.constrained.ceil.f32(float %x, metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i64 @floor64(double %x) strictfp {
; IR-LABEL: define {{.*}} @floor64(
; IR: call {{.*}} @__m68k_strict_round{{.*}}_raw(i32 {{.*}}, i32 {{.*}}, i32 1, i32 0)
; CHECK-LABEL: floor64:
; CHECK: jsr __m68k_strict_rounddf_raw
  %r = call double @llvm.experimental.constrained.floor.f64(double %x, metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define i32 @trunc32(float %x) strictfp {
; IR-LABEL: define {{.*}} @trunc32(
; IR: call {{.*}} @__m68k_strict_round{{.*}}_raw(i32 {{.*}}, i32 2, i32 0)
; CHECK-LABEL: trunc32:
; CHECK: jsr __m68k_strict_roundsf_raw
  %r = call float @llvm.experimental.constrained.trunc.f32(float %x, metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i64 @rint64(double %x) strictfp {
; IR-LABEL: define {{.*}} @rint64(
; IR: call {{.*}} @__m68k_strict_round{{.*}}_raw(i32 {{.*}}, i32 {{.*}}, i32 3, i32 5)
; CHECK-LABEL: rint64:
; CHECK: jsr __m68k_strict_rounddf_raw
  %r = call double @llvm.experimental.constrained.rint.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define i32 @nearby32(float %x) strictfp {
; IR-LABEL: define {{.*}} @nearby32(
; IR: call {{.*}} @__m68k_strict_round{{.*}}_raw(i32 {{.*}}, i32 4, i32 1)
; CHECK-LABEL: nearby32:
; CHECK: jsr __m68k_strict_roundsf_raw
  %r = call float @llvm.experimental.constrained.nearbyint.f32(float %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i32 @ceil32_bits(i32 %bits) strictfp {
; CHECK-LABEL: ceil32_bits:
; CHECK: jsr __m68k_strict_roundsf_raw
  %v = bitcast i32 %bits to float
  %r = call float @llvm.experimental.constrained.ceil.f32(float %v, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}

define i64 @rint64_bits(i64 %bits) strictfp {
; CHECK-LABEL: rint64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
  %v = bitcast i64 %bits to double
  %r = call double @llvm.experimental.constrained.rint.f64(double %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}

define float @ceil32_return(float %x) strictfp {
; CHECK-LABEL: ceil32_return:
; CHECK: jsr __m68k_strict_roundsf_raw
; CHECK: jsr __m68k_strict_rawsf_to_fp
  %r = call float @llvm.experimental.constrained.ceil.f32(float %x, metadata !"fpexcept.strict")
  ret float %r
}

define void @ceil32_unused(float %x) strictfp {
; CHECK-LABEL: ceil32_unused:
; CHECK: jsr __m68k_strict_roundsf_raw
; CHECK-NOT: __m68k_strict_rawsf_to_fp
; CHECK: rts
  %r = call float @llvm.experimental.constrained.ceil.f32(float %x, metadata !"fpexcept.strict")
  ret void
}

define i32 @round_chain(float %x) strictfp {
; CHECK-LABEL: round_chain:
; CHECK: jsr __m68k_strict_roundsf_raw
; CHECK: jsr __m68k_strict_roundsf_raw
  %a = call float @llvm.experimental.constrained.ceil.f32(float %x, metadata !"fpexcept.strict")
  %b = call float @llvm.experimental.constrained.trunc.f32(float %a, metadata !"fpexcept.strict")
  %bits = bitcast float %b to i32
  ret i32 %bits
}

define i32 @rint_zero(float %x) strictfp {
; CHECK-LABEL: rint_zero:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define i32 @rint_zero(
; IR: call i32 @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 3, i32 0)
  %r = call float @llvm.experimental.constrained.rint.f32(float %x, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
define i32 @rint_up(float %x) strictfp {
; CHECK-LABEL: rint_up:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define i32 @rint_up(
; IR: call i32 @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 3, i32 2)
  %r = call float @llvm.experimental.constrained.rint.f32(float %x, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
define i32 @rint_down(float %x) strictfp {
; CHECK-LABEL: rint_down:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define i32 @rint_down(
; IR: call i32 @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 3, i32 3)
  %r = call float @llvm.experimental.constrained.rint.f32(float %x, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}
define i32 @rint_away(float %x) strictfp {
; CHECK-LABEL: rint_away:
; CHECK: jsr __m68k_strict_roundsf_raw
; IR-LABEL: define i32 @rint_away(
; IR: call i32 @__m68k_strict_roundsf_raw(i32 {{.*}}, i32 3, i32 4)
  %r = call float @llvm.experimental.constrained.rint.f32(float %x, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define double @floor64_return(double %x) strictfp {
; CHECK-LABEL: floor64_return:
; CHECK: jsr __m68k_strict_rounddf_raw
; CHECK: jsr __m68k_strict_rawdf_to_fp
  %r = call double @llvm.experimental.constrained.floor.f64(double %x, metadata !"fpexcept.strict")
  ret double %r
}

define void @floor64_unused(double %x) strictfp {
; CHECK-LABEL: floor64_unused:
; CHECK: jsr __m68k_strict_rounddf_raw
; CHECK-NOT: __m68k_strict_rawdf_to_fp
; CHECK: rts
  %r = call double @llvm.experimental.constrained.floor.f64(double %x, metadata !"fpexcept.strict")
  ret void
}

define i64 @ceil64_bits(i64 %bits) strictfp {
; CHECK-LABEL: ceil64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
  %x = bitcast i64 %bits to double
  %r = call double @llvm.experimental.constrained.ceil.f64(double %x, metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}
define i32 @floor32_bits(i32 %bits) strictfp {
; CHECK-LABEL: floor32_bits:
; CHECK: jsr __m68k_strict_roundsf_raw
  %x = bitcast i32 %bits to float
  %r = call float @llvm.experimental.constrained.floor.f32(float %x, metadata !"fpexcept.strict")
  %out = bitcast float %r to i32
  ret i32 %out
}
define i64 @trunc64_bits(i64 %bits) strictfp {
; CHECK-LABEL: trunc64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
  %x = bitcast i64 %bits to double
  %r = call double @llvm.experimental.constrained.trunc.f64(double %x, metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}
define i64 @nearby64_bits(i64 %bits) strictfp {
; CHECK-LABEL: nearby64_bits:
; CHECK: jsr __m68k_strict_rounddf_raw
  %x = bitcast i64 %bits to double
  %r = call double @llvm.experimental.constrained.nearbyint.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %out = bitcast double %r to i64
  ret i64 %out
}
