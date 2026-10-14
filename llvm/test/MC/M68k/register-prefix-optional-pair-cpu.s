# RUN: not llvm-mc -triple=m68k -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# Parsing bare pairs must still reach the normal CPU feature checks.
# CHECK-COUNT-2: error: instruction requires a CPU feature not currently enabled
muls.l d1, d1:d0
divsl.l (%a1), d1:d0
