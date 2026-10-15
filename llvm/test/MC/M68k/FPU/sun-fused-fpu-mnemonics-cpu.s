# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

# Fused aliases keep the existing FPU feature requirement.
# CHECK-COUNT-4: error: instruction requires a CPU feature not currently enabled
faddx fp2,fp2
fmulx fp2,fp2
fmovemx fp0-fp7,sp@-
fsqrtx fp2
