# RUN: not llvm-mc -triple=m68k-linux-gnu -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=m68k-linux-gnu -mcpu=M68010 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s
# RUN: llvm-mc -triple=m68k-linux-gnu -mcpu=M68020 -filetype=obj %s -o /dev/null
# CHECK: PC-relative displacement out of range
# Hand-written assembly may have no usable stack; never insert the veneer.
beq .Lfar
.space 40000
.Lfar:
rts
