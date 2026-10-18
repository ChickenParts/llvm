# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Dynamic FMOVEM.X masks are limited to D0-D7. Control-register masks remain
# exclusive to FMOVEM.L, and the update modes retain their transfer directions.
# ERR-COUNT-5: error:
fmovemx a0,a1@
fmovemx fpcr,a1@
fmovemx a0@-,d0
fmovemx d0,a0@+
fmovemx d0,4(pc)
