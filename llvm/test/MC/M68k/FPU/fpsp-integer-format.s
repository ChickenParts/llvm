# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.o
# RUN: llvm-objdump --mcpu=M68040 -d %t.o | FileCheck %s --check-prefix=DIS

# DIS: fmove.b #5, %fp0
# DIS: fmove.w #7, %fp0

# Integer-format immediate extensions are one word for B/W and two for L.
# ENC: fmove.b #5, %fp0 | encoding: [0xf2,0x3c,0x58,0x00,0x00,0x05]
fmoveb #5,fp0
# ENC: fmove.w #7, %fp0 | encoding: [0xf2,0x3c,0x50,0x00,0x00,0x07]
fmovew #7,fp0

# These vectors are derived from the Motorola M68000 Family PRM FPU fields
# and the GNU m68k-opc-reference.c opcode/mask entries.

# Byte, word, and long integer sources use format fields 110, 100, and 000.
# ENC: fmove.b %d0, %fp0 | encoding: [0xf2,0x00,0x58,0x00]
fmoveb d0,fp0
# ENC: fmove.w %d0, %fp0 | encoding: [0xf2,0x00,0x50,0x00]
fmovew d0,fp0
# ENC: fmove.l %d0, %fp0 | encoding: [0xf2,0x00,0x40,0x00]
fmovel d0,fp0

# FPU-to-Dn uses the memory-direction opmode and the same source format.
# ENC: fmove.b %fp0, %d0 | encoding: [0xf2,0x00,0x78,0x00]
fmoveb fp0,d0
# ENC: fmove.w %fp0, %d0 | encoding: [0xf2,0x00,0x70,0x00]
fmovew fp0,d0
# ENC: fmove.l %fp0, %d0 | encoding: [0xf2,0x00,0x60,0x00]
fmovel fp0,d0

# The ROM addresses stack slots with a signed d16 displacement.
# ENC: fmove.b %fp0, (-84,%a6) | encoding: [0xf2,0x2e,0x78,0x00,0xff,0xac]
fmoveb fp0,a6@(-192 +108)
# ENC: fmove.w %fp0, (-84,%a6) | encoding: [0xf2,0x2e,0x70,0x00,0xff,0xac]
fmovew fp0,a6@(-192 +108)
# ENC: fmove.l %fp0, (-84,%a6) | encoding: [0xf2,0x2e,0x60,0x00,0xff,0xac]
fmovel fp0,a6@(-192 +108)

# Byte, word, and long memory operands use the same format field as Dn.
# ENC: fmove.b (-84,%a6), %fp0 | encoding: [0xf2,0x2e,0x58,0x00,0xff,0xac]
fmoveb a6@(-192 +108),fp0
# ENC: fmove.w (-84,%a6), %fp0 | encoding: [0xf2,0x2e,0x50,0x00,0xff,0xac]
fmovew a6@(-192 +108),fp0
# ENC: fmove.l (-84,%a6), %fp0 | encoding: [0xf2,0x2e,0x40,0x00,0xff,0xac]
fmovel a6@(-192 +108),fp0

# Absolute-long stores use the same integer format and retain the FP source
# register field. FPCR memory transfers select control register 100.
# ENC: fmove.l %fp1, $12345678:l | encoding: [0xf2,0x39,0x60,0x80,0x12,0x34,0x56,0x78]
fmovel fp1,0x12345678
# ENC: fmove.l %fpcr, usercr:l | encoding: [0xf2,0x39,0xb0,0x00,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: usercr, kind: FK_Data_4
fmovel fpcr,usercr
# ENC: fmove.l usercr:l, %fpcr | encoding: [0xf2,0x39,0x90,0x00,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: usercr, kind: FK_Data_4
fmovel usercr,fpcr

# FADD and FSUB accept integer Dn sources in byte, word, and long formats.
# ENC: fadd.b %d0, %fp0 | encoding: [0xf2,0x00,0x58,0x22]
faddb d0,fp0
# ENC: fadd.w %d0, %fp0 | encoding: [0xf2,0x00,0x50,0x22]
faddw d0,fp0
# ENC: fadd.l %d0, %fp0 | encoding: [0xf2,0x00,0x40,0x22]
faddl d0,fp0
# ENC: fsub.b %d0, %fp0 | encoding: [0xf2,0x00,0x58,0x28]
fsubb d0,fp0
# ENC: fsub.w %d0, %fp0 | encoding: [0xf2,0x00,0x50,0x28]
fsubw d0,fp0
# ENC: fsub.l %d0, %fp0 | encoding: [0xf2,0x00,0x40,0x28]
fsubl d0,fp0

# FTST.X register mode sets R/M to zero and leaves the unused EA bits clear.
# ENC: ftst.x %fp0 | encoding: [0xf2,0x00,0x00,0x3a]
ftstx fp0

# DIS: fmove.b %d0, %fp0
# DIS: fmove.w %d0, %fp0
# DIS: fmove.l %d0, %fp0
# DIS: fmove.b %fp0, %d0
# DIS: fmove.w %fp0, %d0
# DIS: fmove.l %fp0, %d0
# DIS: fmove.b %fp0, (-84,%a6)
# DIS: fmove.w %fp0, (-84,%a6)
# DIS: fmove.l %fp0, (-84,%a6)
# DIS: fmove.b (-84,%a6), %fp0
# DIS: fmove.w (-84,%a6), %fp0
# DIS: fmove.l (-84,%a6), %fp0
# DIS: fmove.l %fp1, $12345678:l
# DIS: fmove.l %fpcr, $7c:l
# DIS: fmove.l $7c:l, %fpcr
# DIS: fadd.b %d0, %fp0
# DIS: fadd.w %d0, %fp0
# DIS: fadd.l %d0, %fp0
# DIS: fsub.b %d0, %fp0
# DIS: fsub.w %d0, %fp0
# DIS: fsub.l %d0, %fp0
# DIS: ftst.x %fp0

.data
.globl usercr
usercr:
  .long 0
