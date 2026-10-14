; RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
; RUN:   -mattr=+isa-68881 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s 2>&1 | FileCheck %s

; FINTD's double source format only accepts a memory effective address.
; CHECK: invalid operand for instruction
fintd d0,fp0
