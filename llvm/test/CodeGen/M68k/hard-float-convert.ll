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
