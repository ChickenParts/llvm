; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=BAD

; MOVEC supports the VBR control register, not a general register in the
; control-register operand.
; BAD-COUNT-4: error: invalid operand for instruction
movec %d0, %d1

; USP transfers require an address register.
move.l %usp, %d0

; VBR must likewise not match a generic register operand.
move.l %vbr, %d0

; PEA rejects register-direct effective addresses.
pea %a0
