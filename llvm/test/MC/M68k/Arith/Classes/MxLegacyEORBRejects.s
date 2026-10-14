# RUN: not llvm-mc -triple=m68k -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 | \
# RUN:   FileCheck %s

# EORB-to-CCR is byte-only and only targets CCR, not SR or address registers.
# CHECK: unexpected token parsing operands
# CHECK: invalid operand for instruction
# CHECK: invalid operand for instruction
eorw #16, %ccr
eorb #16, %sr
eorb #16, %a0
