# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Immediate FMOVE to an FP system register is supported only as a long transfer.
# ERR-COUNT-4: error:
fmove.s #0x20, fpcr
fmove.d #0x20, fpsr
fmove.x #0x20, fpcr

# Immediate EA is source-only.
fmovel fpcr, #0x20
