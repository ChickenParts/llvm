; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s
; NeXT keeps the soft scalar ABI even when FP registers are enabled for asm.
; The Linux hard-float runtime helpers return in FP0 and cannot satisfy these
; calls, which consume D0/D1 from the NeXT soft builtins.

define double @mul(double %a, double %b) {
; CHECK-LABEL: _mul:
; CHECK: jsr ___muldf3
; CHECK: move.l %d1,
; CHECK: move.l %d0,
; CHECK: move.l {{.*}}, %d0
; CHECK: move.l {{.*}}, %d1
; CHECK: rts
  %r = fmul double %a, %b
  ret double %r
}

define double @div(double %a, double %b) {
; CHECK-LABEL: _div:
; CHECK: jsr ___divdf3
; CHECK: move.l %d1,
; CHECK: move.l %d0,
; CHECK: move.l {{.*}}, %d0
; CHECK: move.l {{.*}}, %d1
; CHECK: rts
  %r = fdiv double %a, %b
  ret double %r
}

define float @mulf(float %a, float %b) {
; CHECK-LABEL: _mulf:
; CHECK: jsr ___mulsf3
; CHECK: move.l %d0,
; CHECK: move.l {{.*}}, %d0
; CHECK: rts
  %r = fmul float %a, %b
  ret float %r
}
