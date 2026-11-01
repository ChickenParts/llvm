# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# Arithmetic EA sources cannot be address registers, FP registers, or stores.
fadd.s %a0, %fp0
# CHECK: error: invalid operand for instruction
fadd.s %fp0, %fp1
# CHECK: error: invalid operand for instruction
fadd.s %fp0, (%a0)
# CHECK: error: invalid operand for instruction

# Single-format immediates accept the complete signed/unsigned 32-bit bit
# pattern range, and reject values that would otherwise be silently truncated.
fadd.s #0x100000000, %fp0
# CHECK: error: invalid operand for instruction
fcmps #-2147483649, %fp0
# CHECK: error: invalid operand for instruction

# Explicit absolute address widths are validated before encoding.
fadd.d 0x10000:w, %fp0
# CHECK: error: invalid operand for instruction
fadd.x 0x100000000:l, %fp0
# CHECK: error: invalid operand for instruction
