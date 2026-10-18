# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Integer-long absolute loads and stores are supported; an absolute-long
# address still cannot exceed its 32-bit field.
# ERR: error: invalid operand for instruction
fmovel 0x100000000:l,fp0
