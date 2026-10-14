# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding < %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68020 --mattr=+isa-68881 %t \
# RUN:   | FileCheck %s --check-prefix=DIS
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | sed 's/[[:space:]]*| encoding:.*$//' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -mattr=+isa-68881 \
# RUN:       -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=RT

# Unsuffixed Sun FMOVEM selects the transfer format from its register mask.
# The original aliases preserve order and encode identically to canonical
# control (.l) and FP data (.x) masks in both transfer directions.
# ENC: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
fmovem fpc/fps/fpi,a0@(35*4)
# ENC: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
fmovem.l %fpcr/%fpsr/%fpiar, 140(%a0)

# ENC: fmovem.x %fp2-%fp7, (68,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
fmovem fp2/fp3/fp4/fp5/fp6/fp7,a0@(17*4)
# ENC: fmovem.x %fp2-%fp7, (68,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
fmovem.x %fp2-%fp7, 68(%a0)

# ENC: fmovem.x (68,%a0), %fp2-%fp7
# ENC-SAME: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
fmovem a0@(17*4),fp2/fp3/fp4/fp5/fp6/fp7
# ENC: fmovem.x (68,%a0), %fp2-%fp7
# ENC-SAME: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
fmovem.x 68(%a0), %fp2-%fp7

# ENC: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# ENC-SAME: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
fmovem a0@(35*4),fpc/fps/fpi
# ENC: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# ENC-SAME: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
fmovem.l 140(%a0), %fpcr/%fpsr/%fpiar

# Adjacent instructions with opposite mask classes must each select their own
# transfer format in both operand orders.
# ENC: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
fmovem fpc/fps/fpi,a0@(35*4)
# ENC: fmovem.x %fp2-%fp7, (68,%a0)
# ENC-SAME: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
fmovem fp2/fp3/fp4/fp5/fp6/fp7,a0@(17*4)
# ENC: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# ENC-SAME: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
fmovem a0@(35*4),fpc/fps/fpi
# ENC: fmovem.x (68,%a0), %fp2-%fp7
# ENC-SAME: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
fmovem a0@(17*4),fp2/fp3/fp4/fp5/fp6/fp7

# DIS: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# DIS: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# DIS: fmovem.x %fp2-%fp7, (68,%a0)
# DIS: fmovem.x %fp2-%fp7, (68,%a0)
# DIS: fmovem.x (68,%a0), %fp2-%fp7
# DIS: fmovem.x (68,%a0), %fp2-%fp7
# DIS: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# DIS: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# DIS: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
# DIS: fmovem.x %fp2-%fp7, (68,%a0)
# DIS: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
# DIS: fmovem.x (68,%a0), %fp2-%fp7

# RT: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
# RT: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
# RT: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
# RT: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
# RT: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
# RT: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
# RT: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
