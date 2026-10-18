# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Integer-format FMOVE sources cannot be address registers, and FP stores do
# not accept PC-relative EAs. FADD integer operands have the same restriction.
# ERR-COUNT-4: error: invalid operand for instruction
fmoveb a0,fp0
fmovew fp0,a0
faddb a0,fp0
fmoveb fp0,4(pc)

# FTST takes exactly one FP data register. Immediate integer encodings retain
# the byte or word width and reject values that cannot fit that source field.
# ERR: error: unexpected token parsing operands
ftstx fp0,fp1
# ERR-COUNT-2: error: invalid operand for instruction
fmoveb #256,fp0
fmovew #65536,fp0
