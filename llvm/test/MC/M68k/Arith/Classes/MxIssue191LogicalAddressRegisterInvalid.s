# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# AND and OR EA-to-Dn forms do not accept address-register direct sources.
# ERR-COUNT-4: error: invalid operand for instruction
and.w %a0, %d0
and.l %a0, %d0
or.w %a0, %d0
or.l %a0, %d0
