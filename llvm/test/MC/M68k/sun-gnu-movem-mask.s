# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   | sed 's/[[:space:]]*| encoding:.*$//' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding \
# RUN:   | FileCheck %s --check-prefix=RT

# Numeric Sun/GNU MOVEM masks are physical extension-word masks. The same
# literal mask is used with predecrement, postincrement, and ordinary indirect
# addressing. Only register lists use logical register order and reverse for
# predecrement.
# ENC: encoding: [0x48,0xe0,0x01,0x25]
moveml #0x0125,a0@-
# RT: encoding: [0x48,0xe0,0x01,0x25]
# ENC: encoding: [0x48,0xe0,0x01,0x25]
movem.l %d7/%a2/%a5/%a7, -(%a0)
# RT: encoding: [0x48,0xe0,0x01,0x25]
# These are the exact save/restore forms in NeXTROM/diag/dbug_dma.c.
# ENC: encoding: [0x48,0xe7,0xc0,0xc0]
moveml #0xc0c0,sp@-
# RT: encoding: [0x48,0xe7,0xc0,0xc0]

# ENC: encoding: [0x4c,0xd8,0x01,0x25]
moveml a0@+,#0x0125
# RT: encoding: [0x4c,0xd8,0x01,0x25]
# ENC: encoding: [0x4c,0xdf,0x03,0x03]
moveml sp@+,#0x0303
# RT: encoding: [0x4c,0xdf,0x03,0x03]
# ENC: encoding: [0x4c,0xdf,0x03,0x03]
movem.l (%sp)+, %d0/%d1/%a0/%a1
# RT: encoding: [0x4c,0xdf,0x03,0x03]
# ENC: encoding: [0x48,0xd0,0x01,0x25]
moveml #0x0125,a0@
# RT: encoding: [0x48,0xd0,0x01,0x25]
# ENC: encoding: [0x48,0xd0,0x01,0x25]
movem.l %d0/%d2/%d5/%a0, (%a0)
# RT: encoding: [0x48,0xd0,0x01,0x25]
