; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu,+fpu-emulation < %s | FileCheck %s

; Ordinary C floating-point comparisons stay on the runtime helper path. The
; inline-assembly FPU opt-in must not invent a condition-code mapping between
; the FPU status register and the integer CCR.
define i32 @ordered_less(double %x, double %y) {
entry:
  %cmp = fcmp olt double %x, %y
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @unordered(double %x, double %y) {
entry:
  %cmp = fcmp uno double %x, %y
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @conditional_less(double %x, double %y) {
entry:
  %cmp = fcmp olt double %x, %y
  br i1 %cmp, label %yes, label %no

yes:
  ret i32 1

no:
  ret i32 0
}

define double @select_by_compare(double %x, double %y, double %fallback) {
entry:
  %cmp = fcmp olt double %x, %y
  %result = select i1 %cmp, double %x, double %fallback
  ret double %result
}

define float @select_float(i32 %condition, float %yes, float %no) {
entry:
  %take_yes = icmp ne i32 %condition, 0
  %result = select i1 %take_yes, float %yes, float %no
  ret float %result
}

; Exercise the native FP-register select pseudos as well as the ordinary
; integer-register ABI path above: the selected values come directly from
; native-FPU asm outputs and are consumed by another FPU instruction.
define float @select_native_float(i32 %condition, float %x, float %y) {
entry:
  %sin_x = call float asm "fsinx $1,$0", "=f,f"(float %x)
  %cos_y = call float asm "fcosx $1,$0", "=f,f"(float %y)
  %take_x = icmp ne i32 %condition, 0
  %selected = select i1 %take_x, float %sin_x, float %cos_y
  %result = call float asm "fabsx $1,$0", "=f,f"(float %selected)
  ret float %result
}

define double @select_native_double(i32 %condition, double %x, double %y) {
entry:
  %exp_x = call double asm "fetoxx $1,$0", "=f,f"(double %x)
  %sqrt_y = call double asm "fsqrtx $1,$0", "=f,f"(double %y)
  %take_x = icmp ne i32 %condition, 0
  %selected = select i1 %take_x, double %exp_x, double %sqrt_y
  %result = call double asm "fabsx $1,$0", "=f,f"(double %selected)
  ret double %result
}

define double @select_cascade(i32 %first_condition, i32 %second_condition,
                              double %x, double %y, double %fallback) {
entry:
  %take_x = icmp ne i32 %first_condition, 0
  %first = select i1 %take_x, double %x, double %y
  %take_first = icmp ne i32 %second_condition, 0
  %result = select i1 %take_first, double %first, double %fallback
  ret double %result
}

; Negation and absolute value can use exact integer bit operations, while
; square root uses the native FPU instruction.
define double @native_negate(double %x) {
entry:
  %result = fneg double %x
  ret double %result
}

define double @native_abs(double %x) {
entry:
  %result = call double @llvm.fabs.f64(double %x)
  ret double %result
}

define double @native_sqrt(double %x) {
entry:
  %result = call double @llvm.sqrt.f64(double %x)
  ret double %result
}

@indexed_table = external global [0 x double]
@constant_table = private constant [2 x double] [
  double 0x4002D97C7F3321D2, double 0x3FE921FB54442D18
]

define double @load_indexed_double(i32 %index) {
entry:
  %element = getelementptr [0 x double], ptr @indexed_table, i32 0, i32 %index
  %value = load double, ptr %element, align 4
  %result = call double asm "fsqrt.x $1,$0", "=f,f"(double %value)
  ret double %result
}

define double @load_constant_table(i32 %index) {
entry:
  %element = getelementptr [2 x double], ptr @constant_table, i32 0, i32 %index
  %value = load double, ptr %element, align 4
  %result = call double asm "fsqrt.x $1,$0", "=f,f"(double %value)
  ret double %result
}

declare double @llvm.fabs.f64(double)
declare double @llvm.sqrt.f64(double)

; The compare's required unordered/ordered semantics are provided by the
; runtime helpers, using NeXT's symbol prefix.
; CHECK-LABEL: ordered_less:
; CHECK: jsr ___ltdf2
; CHECK-LABEL: unordered:
; CHECK: jsr ___unorddf2
; CHECK-LABEL: conditional_less:
; CHECK: jsr ___ltdf2
; CHECK-LABEL: select_by_compare:
; CHECK: jsr ___ltdf2
; CHECK-LABEL: select_float:
; CHECK: bne
; CHECK-LABEL: select_native_float:
; CHECK: fsin.x
; CHECK: fcos.x
; CHECK: bne
; CHECK: fmove.x %fp{{[0-7]}}, %fp{{[0-7]}}
; CHECK: fabs.x
; CHECK-LABEL: select_native_double:
; CHECK: fetox.x
; CHECK: fsqrt.x
; CHECK: bne
; CHECK: fmove.x %fp{{[0-7]}}, %fp{{[0-7]}}
; CHECK: fabs.x
; CHECK-LABEL: select_cascade:
; CHECK: bne
; CHECK: bne
; CHECK-LABEL: native_negate:
; CHECK: eori.l #-2147483648
; CHECK-LABEL: native_abs:
; CHECK: and.l #2147483647
; CHECK-LABEL: native_sqrt:
; CHECK: fsqrt.x
; CHECK-LABEL: load_indexed_double:
; CHECK: fmove.d
; CHECK: fsqrt.x
; CHECK-LABEL: load_constant_table:
; CHECK: fmove.d
; CHECK: fsqrt.x
