# RUN: not llvm-mc -triple=m68k-linux -mcpu=M68000 -filetype=obj %s -o %t 2>&1 | FileCheck %s
# Full-width displacement effective addresses require 68020 or later.
# CHECK: error: invalid operand for instruction
move.l symbol@GOT.l(%a5), %d0
# CHECK: error: invalid operand for instruction
move.l symbol@GOT.l(%pc), %d0
