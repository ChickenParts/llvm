; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s

.text

; The dynamic-offset form reserves bits 10:9. Do not decode the malformed
; extension as a selector register with an out-of-range number.
.short 0xecd1, 0x0c41

; CHECK: <unknown>
