# RUN: llvm-mc -triple=m68k -mcpu=M68000 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68000 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68000 --mattr=+isa-68881 %t.o \
# RUN:   | FileCheck %s --check-prefix=DIS

# PC displacement and brief PC-index forms use the existing q/k encoders.
# ENC: fadd.x (0,%pc), %fp5
# ENC-SAME: encoding: [0xf2,0x3a,0x4a,0xa2,0x00,0x00]
# DIS: fadd.x (0,%pc), %fp5
faddx pc@(0),fp5

# ENC: fadd.s (6,%pc,%d1), %fp6
# ENC-SAME: encoding: [0xf2,0x3b,0x47,0x22,0x18,0x06]
# DIS: fadd.s (6,%pc,%d1), %fp6
fadds pc@(6,d1),fp6

# ENC: fsub.x (2,%pc,%d0), %fp3
# ENC-SAME: encoding: [0xf2,0x3b,0x49,0xa8,0x08,0x02]
# DIS: fsub.x (2,%pc,%d0), %fp3
fsubx pc@(2,d0),fp3

# ENC: fdiv.s (0,%pc), %fp4
# ENC-SAME: encoding: [0xf2,0x3a,0x46,0x20,0x00,0x00]
# DIS: fdiv.s (0,%pc), %fp4
fdivs pc@(0),fp4

# ENC: fcmp.d (4,%pc), %fp2
# ENC-SAME: encoding: [0xf2,0x3a,0x55,0x38,0x00,0x04]
# DIS: fcmp.d (4,%pc), %fp2
fcmpd pc@(4),fp2
