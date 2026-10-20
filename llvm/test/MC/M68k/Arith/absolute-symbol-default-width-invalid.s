# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Explicit absolute-short operands retain their 16-bit range check across
# register-to-memory arithmetic and address-register arithmetic forms.
# ERR-COUNT-3: error: invalid operand for instruction
eorl %d0, 0x10000:w
orl %d1, 0x10000:w
addaw 0x10000:w, %a0
