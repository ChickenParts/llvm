; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=LEGACY

define float @signed_to_float(i32 %x) {
; HARD-LABEL: signed_to_float:
; HARD-NOT: __floatsisf
; HARD: fmove.l {{.*}}, %fp{{[0-7]}}
; HARD: fmove.s %fp{{[0-7]}},
; HARD: rts
; LEGACY-LABEL: signed_to_float:
; LEGACY: ___floatsisf
  %r = sitofp i32 %x to float
  ret float %r
}

define double @signed_to_double(i32 %x) {
; HARD-LABEL: signed_to_double:
; HARD-NOT: __floatsidf
; HARD: fmove.l {{.*}}, %fp{{[0-7]}}
; HARD: rts
; LEGACY-LABEL: signed_to_double:
; LEGACY: ___floatsidf
  %r = sitofp i32 %x to double
  ret double %r
}

define double @widen(float %x) {
; HARD-LABEL: widen:
; HARD-NOT: __extendsfdf2
; HARD: fmove.s
; HARD: rts
; LEGACY-LABEL: widen:
; LEGACY: ___extendsfdf2
  %r = fpext float %x to double
  ret double %r
}

define float @narrow(double %x) {
; HARD-LABEL: narrow:
; HARD-NOT: __truncdfsf2
; HARD: fmove.d
; HARD: fmove.s %fp{{[0-7]}},
; HARD: fmove.s {{.*}}, %fp{{[0-7]}}
; HARD: rts
; LEGACY-LABEL: narrow:
; LEGACY: fmove.s %fp{{[0-7]}},
; LEGACY: rts
  %r = fptrunc double %x to float
  ret float %r
}
