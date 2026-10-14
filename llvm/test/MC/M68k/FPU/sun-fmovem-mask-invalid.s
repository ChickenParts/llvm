# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -mattr=+isa-68881 -m68k-register-prefix-optional -show-encoding \
# RUN:   %s 2>&1 | FileCheck %s

# CHECK-COUNT-4: error:

# Mixed control/data masks and reversed ranges must remain invalid.
fmovem fp0/fpc,a0@(0)
fmovem fpc/fp0,a0@(0)
fmovem fp5-fp2,a0@(0)
fmovem fpi-fpc,a0@(0)
