# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# FMOVEM.X permits postincrement only as a memory source and predecrement only
# as a memory destination. PC-relative is not a valid destination; immediate
# masks must fit in the static eight-bit register field.
# ERR-COUNT-3: error: invalid operand for instruction
fmovemx a0@-,fp0-fp0
fmovemx fp0-fp0,a0@+
fmovemx fp0-fp0,4(pc)

# ERR: error: expected an 8-bit FPU register mask
fmovemx #0x100,a0@
