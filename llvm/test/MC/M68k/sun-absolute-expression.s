# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC

# The flat absolute forms are byte oracles for their grouped equivalents.
# ENC: encoding: [0x20,0x39,0x02,0x0c,0x00,0x00]
move.l 0x020c0000,%d0
# ENC: encoding: [0x20,0x39,0x02,0x0c,0x00,0x00]
movel (0x020c0000+0),d0

# Nested arithmetic remains an absolute value and folds to the same long
# address as its flat equivalent.
# ENC: encoding: [0x20,0x39,0x02,0x0c,0x00,0x0c]
move.l 0x020c000c,%d0
# ENC: encoding: [0x20,0x39,0x02,0x0c,0x00,0x0c]
movel ((0x020c0000+4)+8),d0
# A unary arithmetic minus inside the grouping remains an absolute expression;
# it is distinct from the pre-decrement marker before the opening parenthesis.
# ENC: encoding: [0x20,0x39,0xff,0xff,0xff,0xfc]
move.l -4,%d0
# ENC: encoding: [0x20,0x39,0xff,0xff,0xff,0xfc]
move.l (-4),%d0

# Grouped constant dereference recognition must leave ordinary memory forms
# intact.
# ENC: encoding: [0x20,0x10]
move.l (%a0),%d0
# Pre-decrement remains a register mode, with the same bytes as before grouped
# absolute expressions were recognized.
# ENC: encoding: [0x20,0x20]
move.l -(%a0),%d0
# ENC: encoding: [0x20,0x30,0x18,0x04]
move.l (4,%a0,%d1),%d0
# ENC: encoding: [0x20,0x28,0x00,0x04]
move.l 4(%a0),%d0
