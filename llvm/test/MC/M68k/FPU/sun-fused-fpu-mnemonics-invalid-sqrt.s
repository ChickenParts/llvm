# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# Only an FPU data register is valid in the one-operand FSQRTX extension.
# CHECK: error: invalid operand for instruction
fsqrtx a0@
# CHECK: error: invalid operand for instruction
fsqrtx d0
# CHECK: error: unexpected token parsing operands
fsqrtx #1
# CHECK: error: too few operands for instruction.
fsqrtx
