; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68010 -d %t | FileCheck %s --check-prefix=M10
; RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=M20

; Raw MSP MOVEC remains unknown on M68010 and decodes on M68020.
.text
.byte 0x4e, 0x7a, 0x18, 0x03

; M10-NOT: movec
; M10: 4e 7a
; M10-NOT: movec
; M10: 18 03
; M10-NOT: movec
; M20: movec %msp, %d1
