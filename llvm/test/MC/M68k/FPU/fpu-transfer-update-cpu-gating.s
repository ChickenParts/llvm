# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# New transfer EAs retain the 68881 CPU requirement.
# ERR-COUNT-4: error: instruction requires a CPU feature not currently enabled
fmovemx a0@,fp0-fp0
fmovemx fp0-fp0,a0@
fmovel sp@+,fpcr
fmovel fpcr,sp@-
