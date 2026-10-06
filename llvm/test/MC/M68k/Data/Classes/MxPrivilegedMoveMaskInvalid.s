; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 | FileCheck %s

; Special registers can be single operands, but cannot form MOVEM masks.
; CHECK: special registers cannot be used in register masks
movem.l %usp/%d0, (%a0)
; CHECK: special registers cannot be used in register masks
movem.l %d0/%vbr, (%a0)
; CHECK: special registers cannot be used in register masks
movem.l %vbr-%a0, (%a0)
; CHECK: invalid register range
movem.l %a2-%a0, (%a1)
