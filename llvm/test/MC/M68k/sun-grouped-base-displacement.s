# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Signed 16-bit endpoints retain word base displacements; grouped equivalents
# produce the same bytes.
# ENC: encoding: [0x20,0x28,0x7f,0xff]
move.l 32767(%a0),%d0
# ENC: encoding: [0x20,0x28,0x7f,0xff]
movel ((32767),%a0),%d0
# ENC: encoding: [0x20,0x28,0x80,0x00]
move.l -32768(%a0),%d0
# ENC: encoding: [0x20,0x28,0x80,0x00]
movel ((-32768),%a0),%d0

# Values outside the signed word range use the full format on M68020.
# ENC: encoding: [0x20,0x30,0x01,0x70,0x00,0x00,0x80,0x00]
move.l 32768(%a0),%d0
# ENC: encoding: [0x20,0x30,0x01,0x70,0x00,0x00,0x80,0x00]
movel ((32768),%a0),%d0
# ENC: encoding: [0x20,0x30,0x01,0x70,0xff,0xff,0x7f,0xff]
move.l -32769(%a0),%d0
# ENC: encoding: [0x20,0x30,0x01,0x70,0xff,0xff,0x7f,0xff]
movel ((-32769),%a0),%d0

# ERR-COUNT-4: error: invalid operand for instruction
