# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC

# NeXT Sun syntax can force the brief displacement width and encode an M68020
# scale in the same index extension. The canonical unit-scale JMP control
# retains its existing encoding.
# CHECK: encoding: [0x3c,0x3b,0x1a,0x06]
movew pc@(6:b,d1:l:2),d6
# CHECK: encoding: [0x4e,0xfb,0x08,0x00]
jmp (0,%pc,%d0)
# CHECK: encoding: [0x4e,0xfb,0x1a,0x06]
jmp pc@(6:b,d1:l:2)

# An unresolved default-width Sun displacement uses the full long base
# displacement; :b above is required to request a PC8 relocation.
# CHECK: encoding: [0x4e,0xfb,0x1b,0x30,0x00,0x00,0x00,0x00]
# CHECK: fixup A - offset: 4, value: external_default+2, kind: FK_PCRel_4
jmp pc@(external_default,d1:l:2)

# An explicitly byte-sized unresolved displacement retains PC8 even with the
# scaled index.
# CHECK: encoding: [0x3c,0x3b,0x1a,A]
# CHECK: fixup A - offset: 3, value: external_indexed+1, kind: FK_PCRel_1
movew pc@(external_indexed:b,d1:l:2),d6

# RELOC: R_68K_PC32 external_default 0x2
# RELOC: R_68K_PC8 external_indexed
