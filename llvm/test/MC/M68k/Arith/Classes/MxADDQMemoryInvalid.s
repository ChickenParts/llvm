# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# The quick field is restricted to constants from one through eight.
# ERR-COUNT-5: error:
addq.l #0, (%a0)
addq.l #9, (%a0)
addq.l #-1, (%a0)
addq.l #quick_count, (%a0)
addq.l #symbolic_count, (%a0)

# PC-relative and immediate destinations are not alterable memory operands;
# byte operations also cannot target an address register directly.
# ERR-COUNT-5: error:
addq.l #1, 4(%pc)
addq.l #1, #4
addq.b #1, %a0
addq.l #1, 0x10000:w
addq.l #1, 0x100000000:l
