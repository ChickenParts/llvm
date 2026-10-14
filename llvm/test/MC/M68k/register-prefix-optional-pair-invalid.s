# RUN: not llvm-mc -triple=m68k -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# CHECK: error: register pair requires data registers
muls.l d1, d1:a0
