# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# CHECK-COUNT-4: error: instruction requires a CPU feature not currently enabled

fmovem fpc/fps/fpi,a0@(35*4)
fmovem fp2/fp3/fp4/fp5/fp6/fp7,a0@(17*4)
fmovem a0@(17*4),fp2/fp3/fp4/fp5/fp6/fp7
fmovem a0@(35*4),fpc/fps/fpi
