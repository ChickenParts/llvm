; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=SOFT
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68000 < %s | FileCheck %s --check-prefix=SOFT
; RUN: not --crash llc -mtriple=m68k-linux-gnu -mcpu=M68030 -mattr=+isa-68882,+hard-float-abi < %s 2>&1 | FileCheck %s --check-prefix=FLOOR
; FLOOR: M68k Linux hard-float ABI requires M68040 or later
;
; Ordinary floating arithmetic must use the FPU when explicitly enabled.

define double @add_double(double %a, double %b) {
; CHECK-LABEL: add_double:
; CHECK-NOT: __adddf3
; CHECK: fdadd
; CHECK: fmove.d %fp{{[0-7]}},
; CHECK-NOT: __adddf3
; CHECK: rts
; SOFT-LABEL: add_double:
; SOFT: __adddf3
  %r = fadd double %a, %b
  ret double %r
}


define float @sub_float(float %a, float %b) {
; CHECK-LABEL: sub_float:
; CHECK-NOT: __subsf3
; CHECK: fssub
; CHECK: fmove.s %fp{{[0-7]}},
; CHECK-NOT: __subsf3
; CHECK: rts
; SOFT-LABEL: sub_float:
; SOFT: __subsf3
  %r = fsub float %a, %b
  ret float %r
}

define double @add_twice(double %a, double %b, double %c) {
; CHECK-LABEL: add_twice:
; CHECK: fdadd
; CHECK: fmove.d %fp{{[0-7]}},
; CHECK: fmove.d {{.*}}, %fp{{[0-7]}}
; CHECK: fdadd
; CHECK: fmove.d %fp{{[0-7]}},
; CHECK: rts
  %first = fadd double %a, %b
  %second = fadd double %first, %c
  ret double %second
}
