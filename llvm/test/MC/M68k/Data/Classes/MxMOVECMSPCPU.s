# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=M00
# RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=M10

# MSP is only present on M68020 and later CPUs.
# M00: instruction requires a CPU feature not currently enabled
# M10: instruction requires a CPU feature not currently enabled
movec %msp, %d0
