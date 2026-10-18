# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CPU

# The new MC forms preserve the existing 68881 CPU gate.
# CPU-COUNT-3: error: instruction requires a CPU feature not currently enabled
fmove.x (%a0), %fp0
fmove.s 0x1234:w, %fp1
fmove.d %fp2, 0x12345678:l
