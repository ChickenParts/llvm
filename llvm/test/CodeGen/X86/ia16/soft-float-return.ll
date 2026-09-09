; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj < %s -o /dev/null
;
; Without x87, f64 uses four legal words, not two illegal i32 registers.
; f80 uses an implicit sret pointer because it needs more than four words.

define double @return_double(double %value) {
  ret double %value
}

; CHECK-LABEL: return_double:
; CHECK-DAG: movw 4(%bp), %ax
; CHECK-DAG: movw 6(%bp), %dx
; CHECK-DAG: movw 8(%bp), %cx
; CHECK-DAG: movw 10(%bp), %bx
; CHECK: retw

define x86_fp80 @return_extended(x86_fp80 %value) {
  ret x86_fp80 %value
}

; CHECK-LABEL: return_extended:
; CHECK: retw
