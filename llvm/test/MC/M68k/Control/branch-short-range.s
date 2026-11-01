# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

# A forced short branch must fail instead of relaxing to a word displacement.
beq.b .Ltarget
.space 128
.Ltarget:
rts

# CHECK: error:
# CHECK-SAME: PC-relative displacement out of range
