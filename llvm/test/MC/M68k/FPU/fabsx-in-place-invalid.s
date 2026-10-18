# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# The legacy one-operand form accepts an FP data register, not an integer
# register.
# CHECK: error: invalid operand for instruction
fabsx d0
