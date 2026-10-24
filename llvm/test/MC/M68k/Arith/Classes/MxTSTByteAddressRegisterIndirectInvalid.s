# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# A byte TST may use address-register indirect, but not the address register
# itself as a byte-sized data operand.
# ERR: error: invalid operand for instruction
tstb a0
