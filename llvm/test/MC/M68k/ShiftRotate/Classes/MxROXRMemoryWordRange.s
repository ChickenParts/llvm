# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s --check-prefix=ERR

# M68000 address-register displacements are signed 16-bit values.
# ERR-COUNT-2: error: invalid operand for instruction
roxrw a0@(32768)
roxrw a0@(-32769)
