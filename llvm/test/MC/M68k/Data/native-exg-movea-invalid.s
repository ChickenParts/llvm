# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# CHECK: error: invalid operand for instruction
exg %d0,%fp0
# CHECK: error: unexpected token parsing operands
movea.b %d0,%a1
# CHECK: error: invalid operand for instruction
movea.l (%a0),(%a1)
