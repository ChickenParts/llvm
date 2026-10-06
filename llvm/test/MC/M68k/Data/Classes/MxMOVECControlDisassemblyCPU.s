; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68010 -d %t | FileCheck %s --check-prefix=M10
; RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=M20

; A raw CACR MOVEC must remain undecoded on M68010, although the same opcode
; decodes on M68020.
.text
.byte 0x4e, 0x7a, 0x30, 0x02

; M10-NOT: movec
; M10: 4e 7a
; M10-NOT: movec
; M10: 30 02
; M10-NOT: movec
; M20: movec %cacr, %d3
