# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=NOFPU

# These new integer-format FPU instructions require an enabled FPU.
# NOFPU-COUNT-3: error: instruction requires a CPU feature not currently enabled
fmoveb d0,fp0
faddb d0,fp0
ftstx fp0
