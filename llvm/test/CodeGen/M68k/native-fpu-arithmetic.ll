; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s
;
; Ordinary floating arithmetic must use the FPU when explicitly enabled.

define double @add_double(double %a, double %b) {
; CHECK-LABEL: add_double:
; CHECK-NOT: __adddf3
; CHECK: fadd
; CHECK-NOT: __adddf3
; CHECK: rts
  %r = fadd double %a, %b
  ret double %r
}
