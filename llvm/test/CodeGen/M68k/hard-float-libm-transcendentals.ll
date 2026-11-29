; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=-isa-68881,-isa-68882 < %s | FileCheck %s --check-prefix=SOFT
;
; The 68040 and 68060 do not implement the 68881 transcendental operations.
; Hard-float Linux must use its ABI-matched libm calls instead of selecting
; unsupported FPU instructions for ordinary math intrinsics.

declare float @llvm.sin.f32(float)
declare double @llvm.sin.f64(double)
declare float @llvm.cos.f32(float)
declare double @llvm.cos.f64(double)
declare float @llvm.tan.f32(float)
declare double @llvm.tan.f64(double)
declare float @llvm.exp.f32(float)
declare double @llvm.exp.f64(double)
declare float @llvm.exp2.f32(float)
declare double @llvm.exp2.f64(double)
declare float @llvm.log.f32(float)
declare double @llvm.log.f64(double)
declare float @llvm.log2.f32(float)
declare double @llvm.log2.f64(double)
declare float @llvm.log10.f32(float)
declare double @llvm.log10.f64(double)
declare float @llvm.pow.f32(float, float)
declare double @llvm.pow.f64(double, double)
declare float @llvm.powi.f32.i32(float, i32)
declare double @llvm.powi.f64.i32(double, i32)
declare { float, float } @llvm.sincos.f32(float)
declare { double, double } @llvm.sincos.f64(double)

define float @sin_f32(float %x) {
; HARD-LABEL: sin_f32:
; HARD: sinf
; HARD-NOT: fsin
; SOFT-LABEL: sin_f32:
; SOFT: jsr sinf
; SOFT-NOT: fsin
  %r = call float @llvm.sin.f32(float %x)
  ret float %r
}

define double @sin_f64(double %x) {
; HARD-LABEL: sin_f64:
; HARD: sin
; HARD-NOT: fsin
; SOFT-LABEL: sin_f64:
; SOFT: jsr sin
; SOFT-NOT: fsin
  %r = call double @llvm.sin.f64(double %x)
  ret double %r
}

define float @cos_f32(float %x) {
; HARD-LABEL: cos_f32:
; HARD: cosf
; HARD-NOT: fcos
; SOFT-LABEL: cos_f32:
; SOFT: jsr cosf
; SOFT-NOT: fcos
  %r = call float @llvm.cos.f32(float %x)
  ret float %r
}

define double @cos_f64(double %x) {
; HARD-LABEL: cos_f64:
; HARD: cos
; HARD-NOT: fcos
; SOFT-LABEL: cos_f64:
; SOFT: jsr cos
; SOFT-NOT: fcos
  %r = call double @llvm.cos.f64(double %x)
  ret double %r
}

define float @tan_f32(float %x) {
; HARD-LABEL: tan_f32:
; HARD: tanf
  %r = call float @llvm.tan.f32(float %x)
  ret float %r
}

define double @tan_f64(double %x) {
; HARD-LABEL: tan_f64:
; HARD: tan
  %r = call double @llvm.tan.f64(double %x)
  ret double %r
}

define float @exp_f32(float %x) {
; HARD-LABEL: exp_f32:
; HARD: expf
  %r = call float @llvm.exp.f32(float %x)
  ret float %r
}

define double @exp_f64(double %x) {
; HARD-LABEL: exp_f64:
; HARD: exp
  %r = call double @llvm.exp.f64(double %x)
  ret double %r
}

define float @exp2_f32(float %x) {
; HARD-LABEL: exp2_f32:
; HARD: exp2f
  %r = call float @llvm.exp2.f32(float %x)
  ret float %r
}

define double @exp2_f64(double %x) {
; HARD-LABEL: exp2_f64:
; HARD: exp2
  %r = call double @llvm.exp2.f64(double %x)
  ret double %r
}

define float @log_f32(float %x) {
; HARD-LABEL: log_f32:
; HARD: logf
  %r = call float @llvm.log.f32(float %x)
  ret float %r
}

define double @log_f64(double %x) {
; HARD-LABEL: log_f64:
; HARD: log
  %r = call double @llvm.log.f64(double %x)
  ret double %r
}

define float @log2_f32(float %x) {
; HARD-LABEL: log2_f32:
; HARD: log2f
  %r = call float @llvm.log2.f32(float %x)
  ret float %r
}

define double @log2_f64(double %x) {
; HARD-LABEL: log2_f64:
; HARD: log2
  %r = call double @llvm.log2.f64(double %x)
  ret double %r
}

define float @log10_f32(float %x) {
; HARD-LABEL: log10_f32:
; HARD: log10f
  %r = call float @llvm.log10.f32(float %x)
  ret float %r
}

define double @log10_f64(double %x) {
; HARD-LABEL: log10_f64:
; HARD: log10
  %r = call double @llvm.log10.f64(double %x)
  ret double %r
}

define float @pow_f32(float %x, float %y) {
; HARD-LABEL: pow_f32:
; HARD: powf
; SOFT-LABEL: pow_f32:
; SOFT: jsr powf
  %r = call float @llvm.pow.f32(float %x, float %y)
  ret float %r
}

define double @pow_f64(double %x, double %y) {
; HARD-LABEL: pow_f64:
; HARD: pow
; SOFT-LABEL: pow_f64:
; SOFT: jsr pow
  %r = call double @llvm.pow.f64(double %x, double %y)
  ret double %r
}

define float @powi_f32(float %x, i32 %n) {
; HARD-LABEL: powi_f32:
; HARD: __powisf2
; SOFT-LABEL: powi_f32:
; SOFT: jsr __powisf2
  %r = call float @llvm.powi.f32.i32(float %x, i32 %n)
  ret float %r
}

define double @powi_f64(double %x, i32 %n) {
; HARD-LABEL: powi_f64:
; HARD: __powidf2
; SOFT-LABEL: powi_f64:
; SOFT: jsr __powidf2
  %r = call double @llvm.powi.f64.i32(double %x, i32 %n)
  ret double %r
}

define float @sincos_f32(float %x) {
; HARD-LABEL: sincos_f32:
; HARD: sincosf
; SOFT-LABEL: sincos_f32:
; SOFT: jsr sincosf
  %pair = call { float, float } @llvm.sincos.f32(float %x)
  %s = extractvalue { float, float } %pair, 0
  ret float %s
}

define double @sincos_f64(double %x) {
; HARD-LABEL: sincos_f64:
; HARD: sincos
; SOFT-LABEL: sincos_f64:
; SOFT: jsr sincos
  %pair = call { double, double } @llvm.sincos.f64(double %x)
  %s = extractvalue { double, double } %pair, 0
  ret double %s
}
