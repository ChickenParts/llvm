; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT

; Linux hard float passes arguments on the stack and returns scalar FP in FP0.
define double @identity(double %x) {
; HARD-LABEL: identity:
; HARD: fmove.d {{.*}}%fp0
; HARD-NOT: %d0
; HARD: rts
; NEXT-LABEL: identity:
; NEXT: %d0
; NEXT: %d1
; NEXT: rts
  ret double %x
}

define float @identity_float(float %x) {
; HARD-LABEL: identity_float:
; HARD: fmove.s {{.*}}%fp0
; HARD: rts
; NEXT-LABEL: identity_float:
; NEXT: %d0
; NEXT: rts
  ret float %x
}

declare double @callee(double)
define double @invoke(double %x) {
; HARD-LABEL: invoke:
; HARD: fmove.d {{.*}}%fp0
; HARD: fmove.d %fp0, {{.*}}%sp
; HARD: jsr {{.*}}callee
; HARD: rts
  %r = call double @callee(double %x)
  ret double %r
}

declare double @variadic(i32, ...)
define double @invoke_variadic(double %x) {
; HARD-LABEL: invoke_variadic:
; HARD: fmove.d {{.*}}%fp0
; HARD: fmove.d %fp0, {{.*}}%sp
; HARD: jsr {{.*}}variadic
; HARD: rts
  %r = call double (i32, ...) @variadic(i32 1, double %x)
  ret double %r
}
