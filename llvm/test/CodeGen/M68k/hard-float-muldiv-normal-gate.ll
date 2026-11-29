; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=SOFT
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=LOCAL

define float @mul_f32(float %a, float %b) {
  %r = fmul float %a, %b
  ret float %r
}

define float @div_f32(float %a, float %b) {
  %r = fdiv float %a, %b
  ret float %r
}

define double @mul_f64(double %a, double %b) {
  %r = fmul double %a, %b
  ret double %r
}

define double @div_f64(double %a, double %b) {
  %r = fdiv double %a, %b
  ret double %r
}

define float @mul_f32_strictfp(float %a, float %b) strictfp {
  %r = fmul float %a, %b
  ret float %r
}

define float @mul_f32_optsize(float %a, float %b) optsize {
  %r = fmul float %a, %b
  ret float %r
}

define float @mul_f32_optnone(float %a, float %b) noinline optnone {
  %r = fmul float %a, %b
  ret float %r
}

define float @mul_intermediate_f32(float %a, float %b, float %c) {
  %x = fadd float %a, %b
  %r = fmul float %x, %c
  ret float %r
}

define float @mul_shared_arg_fallback(float %a, float %b, float %c) {
  %eligible = fmul float %a, %b
  %later_ineligible = fmul float %a, %c
  %other = fadd float %c, %c
  %sum = fadd float %later_ineligible, %other
  %r = fadd float %eligible, %sum
  ret float %r
}

define float @mul_loaded_f32(ptr %left, ptr %right) {
  %a = load float, ptr %left, align 4
  %b = load float, ptr %right, align 4
  %r = fmul float %a, %b
  ret float %r
}

define double @mul_volatile_loaded_f64(ptr %left, ptr %right) {
  %a = load volatile double, ptr %left, align 4
  %b = load volatile double, ptr %right, align 4
  %r = fmul double %a, %b
  ret double %r
}

define float @mul_local_volatile_f32(float %a, float %b) {
  %slot = alloca float, align 4
  store volatile float %a, ptr %slot, align 4
  %input = load volatile float, ptr %slot, align 4
  %r = fmul float %input, %b
  ret float %r
}

; HARD-LABEL: mul_f32:
; HARD-NOT: fmovem.x
; HARD: cmpi.l #254
; HARD: cmpi.l #128
; HARD: cmpi.l #379
; HARD: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: div_f32:
; HARD-NOT: fmovem.x
; HARD: cmpi.l #254
; HARD: cmpi.l #-125
; HARD: cmpi.l #126
; HARD: fsdiv.x
; HARD: jsr __divsf3
; HARD-LABEL: mul_f64:
; HARD-NOT: fmovem.x
; HARD: cmpi.l #2046
; HARD: cmpi.l #1024
; HARD: cmpi.l #3067
; HARD: fdmul.x
; HARD: jsr __muldf3

; LOCAL-LABEL: mul_local_volatile_f32:
; LOCAL: move.l {{.*}}, %d
; LOCAL-NOT: fmove.s
; LOCAL: cmpi.l #254
; LOCAL: fsmul.x
; LOCAL: jsr __mulsf3
; HARD-LABEL: div_f64:
; HARD-NOT: fmovem.x
; HARD: cmpi.l #2046
; HARD: cmpi.l #-1021
; HARD: cmpi.l #1022
; HARD: fddiv.x
; HARD: jsr __divdf3
; HARD-LABEL: mul_f32_strictfp:
; HARD-NOT: cmpi.l #379
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_f32_optsize:
; HARD-NOT: cmpi.l #379
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_f32_optnone:
; HARD-NOT: cmpi.l #379
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_intermediate_f32:
; HARD-NOT: cmpi.l #379
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_shared_arg_fallback:
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-NOT: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_loaded_f32:
; HARD-NOT: fmove.s
; HARD: cmpi.l #254
; HARD: cmpi.l #128
; HARD: cmpi.l #379
; HARD: fsmul.x
; HARD: jsr __mulsf3
; HARD-LABEL: mul_volatile_loaded_f64:
; HARD-NOT: fmove.d
; HARD: cmpi.l #2046
; HARD: cmpi.l #1024
; HARD: cmpi.l #3067
; HARD: fdmul.x
; HARD: jsr __muldf3

; SOFT-LABEL: mul_f32:
; SOFT-NOT: cmpi.l #379
; SOFT-NOT: fsmul.x
; SOFT: jsr __mulsf3
; SOFT-LABEL: div_f32:
; SOFT-NOT: cmpi.l #126
; SOFT-NOT: fsdiv.x
; SOFT: jsr __divsf3
; SOFT-LABEL: mul_f64:
; SOFT-NOT: cmpi.l #3067
; SOFT-NOT: fdmul.x
; SOFT: jsr __muldf3
; SOFT-LABEL: div_f64:
; SOFT-NOT: cmpi.l #1022
; SOFT-NOT: fddiv.x
; SOFT: jsr __divdf3

; NEXT-LABEL: _mul_f32:
; NEXT-NOT: fmovem.x
; NEXT-NOT: fsmul.x
; NEXT: jsr ___mulsf3
; NEXT-LABEL: _div_f32:
; NEXT-NOT: fmovem.x
; NEXT-NOT: fsdiv.x
; NEXT: jsr ___divsf3
; NEXT-LABEL: _mul_f64:
; NEXT-NOT: fmovem.x
; NEXT-NOT: fdmul.x
; NEXT: jsr ___muldf3
; NEXT-LABEL: _div_f64:
; NEXT-NOT: fmovem.x
; NEXT-NOT: fddiv.x
; NEXT: jsr ___divdf3
