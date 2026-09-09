; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=compact -O0 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=large -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -mattr=+x87 -target-abi=compact -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null

; FP constants introduced after type legalization must not create far i32
; constant-pool pointers. Preserve their exact bits in a near stack slot.
define double @constant_double() {
; CHECK-LABEL: constant_double:
; CHECK: movw $16412,
; CHECK: fldl
  ret double 7.0
}
define float @constant_float() {
; CHECK-LABEL: constant_float:
; CHECK: movw $16448,
; CHECK: flds
  ret float 3.0
}
define x86_fp80 @constant_extended() {
; CHECK-LABEL: constant_extended:
; CHECK: fldt
  ret x86_fp80 0xK4002B000000000000000
}
define double @native_zero() {
; CHECK-LABEL: native_zero:
; CHECK: fldz
  ret double 0.0
}
