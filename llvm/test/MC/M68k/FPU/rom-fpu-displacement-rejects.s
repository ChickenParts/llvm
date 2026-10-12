; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -mattr=+isa-68881 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=OPERAND

; A double-precision FINT source cannot be a data register direct EA.
; OPERAND: invalid operand for instruction
fint.d %d0, %fp0
