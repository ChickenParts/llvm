# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 %s 2>&1 | FileCheck %s
# CHECK: error: invalid operand for instruction
add.b %d0, %a0
# CHECK: error: invalid operand for instruction
sub.b %d0, %a0
# CHECK: error: invalid operand for instruction
cmp.b %d0, %a0
