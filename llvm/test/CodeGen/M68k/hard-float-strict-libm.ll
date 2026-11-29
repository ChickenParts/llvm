; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD

; The 68040/68060 strict scalar libm-equivalent intrinsics must retain their
; exception ordering while lowering through the hard-float ABI's libm.

declare float @llvm.experimental.constrained.sin.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.sin.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.cos.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.cos.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.tan.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.tan.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.asin.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.asin.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.acos.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.acos.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.atan.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.atan.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.atan2.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.atan2.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.sinh.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.sinh.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.cosh.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.cosh.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.tanh.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.tanh.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.exp.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.exp.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.exp2.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.exp2.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.log.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.log.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.log2.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.log2.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.log10.f32(float, metadata, metadata)
declare double @llvm.experimental.constrained.log10.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.pow.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.pow.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)

define float @strict_sin_f32(float %x) strictfp {
; HARD-LABEL: strict_sin_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}sinf
  %r = call float @llvm.experimental.constrained.sin.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_sin_f64(double %x) strictfp {
; HARD-LABEL: strict_sin_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}sin
  %r = call double @llvm.experimental.constrained.sin.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define void @strict_sin_unused_f32(float %x) strictfp {
; HARD-LABEL: strict_sin_unused_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}sinf
; HARD-NOT: __m68k_fp80_to_sf_bits
; HARD: rts
  %r = call float @llvm.experimental.constrained.sin.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define float @strict_cos_f32(float %x) strictfp {
; HARD-LABEL: strict_cos_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}cosf
  %r = call float @llvm.experimental.constrained.cos.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_cos_f64(double %x) strictfp {
; HARD-LABEL: strict_cos_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}cos
  %r = call double @llvm.experimental.constrained.cos.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_tan_f32(float %x) strictfp {
; HARD-LABEL: strict_tan_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}tanf
  %r = call float @llvm.experimental.constrained.tan.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_tan_f64(double %x) strictfp {
; HARD-LABEL: strict_tan_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}tan
  %r = call double @llvm.experimental.constrained.tan.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_asin_f32(float %x) strictfp {
; HARD-LABEL: strict_asin_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}asinf
  %r = call float @llvm.experimental.constrained.asin.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_asin_f64(double %x) strictfp {
; HARD-LABEL: strict_asin_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}asin
  %r = call double @llvm.experimental.constrained.asin.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_acos_f32(float %x) strictfp {
; HARD-LABEL: strict_acos_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}acosf
  %r = call float @llvm.experimental.constrained.acos.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_acos_f64(double %x) strictfp {
; HARD-LABEL: strict_acos_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}acos
  %r = call double @llvm.experimental.constrained.acos.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_atan_f32(float %x) strictfp {
; HARD-LABEL: strict_atan_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}atanf
  %r = call float @llvm.experimental.constrained.atan.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_atan_f64(double %x) strictfp {
; HARD-LABEL: strict_atan_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}atan
  %r = call double @llvm.experimental.constrained.atan.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_atan2_f32(float %x, float %y) strictfp {
; HARD-LABEL: strict_atan2_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}atan2f
  %r = call float @llvm.experimental.constrained.atan2.f32(float %x, float %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_atan2_f64(double %x, double %y) strictfp {
; HARD-LABEL: strict_atan2_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}atan2
  %r = call double @llvm.experimental.constrained.atan2.f64(double %x, double %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_sinh_f32(float %x) strictfp {
; HARD-LABEL: strict_sinh_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}sinhf
  %r = call float @llvm.experimental.constrained.sinh.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_sinh_f64(double %x) strictfp {
; HARD-LABEL: strict_sinh_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}sinh
  %r = call double @llvm.experimental.constrained.sinh.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_cosh_f32(float %x) strictfp {
; HARD-LABEL: strict_cosh_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}coshf
  %r = call float @llvm.experimental.constrained.cosh.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_cosh_f64(double %x) strictfp {
; HARD-LABEL: strict_cosh_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}cosh
  %r = call double @llvm.experimental.constrained.cosh.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_tanh_f32(float %x) strictfp {
; HARD-LABEL: strict_tanh_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}tanhf
  %r = call float @llvm.experimental.constrained.tanh.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_tanh_f64(double %x) strictfp {
; HARD-LABEL: strict_tanh_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}tanh
  %r = call double @llvm.experimental.constrained.tanh.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_exp_f32(float %x) strictfp {
; HARD-LABEL: strict_exp_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}expf
  %r = call float @llvm.experimental.constrained.exp.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_exp_f64(double %x) strictfp {
; HARD-LABEL: strict_exp_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}exp
  %r = call double @llvm.experimental.constrained.exp.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_exp2_f32(float %x) strictfp {
; HARD-LABEL: strict_exp2_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}exp2f
  %r = call float @llvm.experimental.constrained.exp2.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_exp2_f64(double %x) strictfp {
; HARD-LABEL: strict_exp2_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}exp2
  %r = call double @llvm.experimental.constrained.exp2.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_log_f32(float %x) strictfp {
; HARD-LABEL: strict_log_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}logf
  %r = call float @llvm.experimental.constrained.log.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_log_f64(double %x) strictfp {
; HARD-LABEL: strict_log_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}log
  %r = call double @llvm.experimental.constrained.log.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_log2_f32(float %x) strictfp {
; HARD-LABEL: strict_log2_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}log2f
  %r = call float @llvm.experimental.constrained.log2.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_log2_f64(double %x) strictfp {
; HARD-LABEL: strict_log2_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}log2
  %r = call double @llvm.experimental.constrained.log2.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_log10_f32(float %x) strictfp {
; HARD-LABEL: strict_log10_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}log10f
  %r = call float @llvm.experimental.constrained.log10.f32(float %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_log10_f64(double %x) strictfp {
; HARD-LABEL: strict_log10_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}log10
  %r = call double @llvm.experimental.constrained.log10.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

define float @strict_pow_f32(float %x, float %y) strictfp {
; HARD-LABEL: strict_pow_f32:
; HARD-NOT: fmove
; HARD: jsr {{.*}}powf
  %r = call float @llvm.experimental.constrained.pow.f32(float %x, float %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}

define double @strict_pow_f64(double %x, double %y) strictfp {
; HARD-LABEL: strict_pow_f64:
; HARD-NOT: fmove
; HARD: jsr {{.*}}pow
  %r = call double @llvm.experimental.constrained.pow.f64(double %x, double %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

; Exercise both sides of the libm call as constrained arithmetic. The raw
; operation graph must pass the first result through the libm ABI boundary and
; consume the exact libm result in the final strict addition.
define float @strict_sin_chain_f32(float %x) strictfp {
; HARD-LABEL: strict_sin_chain_f32:
; HARD: jsr {{.*}}__m68k_strict_addsf_raw
; HARD-NOT: fmove
; HARD: jsr {{.*}}sinf
; HARD: jsr {{.*}}__m68k_strict_addsf_bits
  %before = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.250000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %sine = call float @llvm.experimental.constrained.sin.f32(float %before, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %after = call float @llvm.experimental.constrained.fadd.f32(float %sine, float 2.500000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %after
}

define double @strict_sin_chain_f64(double %x) strictfp {
; HARD-LABEL: strict_sin_chain_f64:
; HARD: jsr {{.*}}__m68k_strict_adddf_raw
; HARD-NOT: fmove
; HARD: jsr {{.*}}sin
; HARD: jsr {{.*}}__m68k_strict_adddf_bits
  %before = call double @llvm.experimental.constrained.fadd.f64(double %x, double 1.250000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %sine = call double @llvm.experimental.constrained.sin.f64(double %before, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %after = call double @llvm.experimental.constrained.fadd.f64(double %sine, double 2.500000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %after
}
