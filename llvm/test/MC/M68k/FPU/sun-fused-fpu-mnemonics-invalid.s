# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# Fused FMOVEM retains the native eight-bit static mask validation.
# CHECK: error: expected an 8-bit FPU register mask
fmovemx #0x100,sp@-
