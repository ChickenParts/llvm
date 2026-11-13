; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s

declare void @callback()
declare double @double_identity(double)
declare void @float_sink(float)
declare float @float_identity(float)
declare float @float_binary(float, float)

@float_constant = private constant float 2.25

define double @double_return(double %x) {
  ret double %x
}

define void @double_call_result(double %x) {
  %result = call double @double_identity(double %x)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %result)
  ret void
}

define void @float_call_result(float %x) {
  %result = call float @float_identity(float %x)
  call void asm sideeffect "fadd.x $0,$0", "f"(float %result)
  ret void
}

define void @float_constant_stack_argument() {
  call void @float_sink(float 2.25)
  ret void
}

define float @float_inlineasm_return(float %value) {
  %result = call float asm sideeffect "fadd.x $1,$0", "=f,f"(float %value)
  ret float %result
}

define double @double_inlineasm_return(double %value) {
  %result = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %value)
  ret double %result
}

define float @float_constant_binary_arguments() {
  %result = call float @float_binary(float 5.5, float 2.25)
  ret float %result
}

define double @extend_float_constant() {
  %value = load float, ptr @float_constant
  %extended = fpext float %value to double
  ret double %extended
}

define void @fp_value_across_call(double %x) {
  %value = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  call void @callback()
  call void asm sideeffect "fadd.x $0,$0", "f"(double %value)
  ret void
}

define void @fp_spill_pressure(double %x) {
  %v0 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v1 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v2 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v3 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v4 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v5 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v6 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v7 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v8 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  %v9 = call double asm sideeffect "fadd.x $1,$0", "=f,f"(double %x)
  call void @callback()
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v0)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v1)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v2)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v3)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v4)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v5)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v6)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v7)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v8)
  call void asm sideeffect "fadd.x $0,$0", "f"(double %v9)
  ret void
}

define double @ordinary_add_stays_softfloat(double %x, double %y) {
  %sum = fadd double %x, %y
  ret double %sum
}

; D0:D1 remain the NeXT double return registers.
; CHECK-LABEL: double_return:
; CHECK: move.l {{.*}}, %d0
; CHECK: move.l {{.*}}, %d1
; CHECK: rts

; Calls return through D0:D1 and can still be used as an FPU constraint.
; CHECK-LABEL: double_call_result:
; CHECK: jsr _double_identity
; CHECK: move.l %d1,
; CHECK: move.l %d0,
; CHECK: fmove.d
; CHECK: fadd.x

; Float calls preserve the D0 return bits through the typed stack bridge.
; CHECK-LABEL: float_call_result:
; CHECK: jsr _float_identity
; CHECK: move.l %d0,
; CHECK: fmove.s
; CHECK: fadd.x

; Float arguments remain four-byte stack values in native-FPU mode.
; CHECK-LABEL: float_constant_stack_argument:
; CHECK: move.l #1074790400, (%sp)
; CHECK: jsr _float_sink

; A single-precision inline-asm result is bridged back to the integer ABI.
; CHECK-LABEL: float_inlineasm_return:
; CHECK: fadd.x
; CHECK: fmove.s %fp{{[0-7]}}, ({{.*}})
; CHECK: move.l ({{.*}}), %d0

; Double results are materialized at D0:D1 through an FMOVE.D bridge.
; CHECK-LABEL: double_inlineasm_return:
; CHECK: fadd.x
; CHECK: fmove.d %fp{{[0-7]}}, ({{.*}})
; CHECK: move.l ({{.*}}), %d0
; CHECK: move.l ({{.*}}), %d1

; Float-to-double extension keeps using the soft-float helper.
; CHECK-LABEL: extend_float_constant:
; CHECK: fmove.s
; CHECK: jsr ___extendsfdf2

; FP2-FP7 are callee-saved, with full 96-bit extended spills around calls.
; CHECK-LABEL: fp_value_across_call:
; CHECK: fmove.x %fp2, ({{.*}})
; CHECK: jsr _callback
; CHECK: fadd.x
; CHECK: fmove.x ({{.*}}), %fp2

; Typed double spills use FMOVE.D while physical callee saves use FMOVE.X.
; The six physical save slots occupy distinct 12-byte ranges.
; CHECK-LABEL: fp_spill_pressure:
; CHECK: fmove.x %fp2, ([[#BASE:]],%sp)
; CHECK-NEXT: .cfi_offset %fp2, -16
; CHECK-NEXT: fmove.x %fp3, ([[#BASE-12]],%sp)
; CHECK-NEXT: .cfi_offset %fp3, -28
; CHECK-NEXT: fmove.x %fp4, ([[#BASE-24]],%sp)
; CHECK-NEXT: .cfi_offset %fp4, -40
; CHECK-NEXT: fmove.x %fp5, ([[#BASE-36]],%sp)
; CHECK-NEXT: .cfi_offset %fp5, -52
; CHECK-NEXT: fmove.x %fp6, ([[#BASE-48]],%sp)
; CHECK-NEXT: .cfi_offset %fp6, -64
; CHECK-NEXT: fmove.x %fp7, ([[#BASE-60]],%sp)
; CHECK-NEXT: .cfi_offset %fp7, -76
; CHECK: fmove.d %fp{{[0-7]}}, ({{.*}})
; CHECK: fmove.d ({{.*}}), %fp{{[0-7]}}
; CHECK: fmove.x ([[#BASE]],%sp), %fp2
; CHECK-NEXT: fmove.x ([[#BASE-12]],%sp), %fp3
; CHECK-NEXT: fmove.x ([[#BASE-24]],%sp), %fp4
; CHECK-NEXT: fmove.x ([[#BASE-36]],%sp), %fp5
; CHECK-NEXT: fmove.x ([[#BASE-48]],%sp), %fp6
; CHECK-NEXT: fmove.x ([[#BASE-60]],%sp), %fp7

; The native-FPU feature is limited to inline asm transfers in this slice.
; CHECK-LABEL: ordinary_add_stays_softfloat:
; CHECK: jsr ___adddf3
