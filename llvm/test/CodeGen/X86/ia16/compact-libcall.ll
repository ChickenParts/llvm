; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 -filetype=obj < %s -o /dev/null
;
; Compact has 32-bit data pointers but 16-bit code pointers. Compiler runtime
; symbols must use the code width, just like explicit source-level calls.

define i32 @signed_remainder(i32 %a, i32 %b) {
  %value = srem i32 %a, %b
  ret i32 %value
}

; CHECK-LABEL: signed_remainder:
; CHECK: callw __modsi3
; CHECK: retw
