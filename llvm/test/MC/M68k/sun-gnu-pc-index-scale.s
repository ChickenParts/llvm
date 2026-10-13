# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.o
# RUN: llvm-objdump -d --mcpu=M68020 %t.o | FileCheck %s --check-prefix=DIS
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC

# NeXT Sun syntax can force the brief displacement width and encode an M68020
# scale in the same index extension. The canonical unit-scale JMP control
# retains its existing encoding.
# CHECK: encoding: [0x3c,0x3b,0x1a,0x06]
movew pc@(6:b,d1:l:2),d6
# The index width is independent of the scale.
# CHECK: encoding: [0x3c,0x3b,0x10,0x06]
# DIS: move.w (6,%pc,%d1.W), %d6
movew pc@(6,d1:w),d6
# CHECK: encoding: [0x3c,0x3b,0x10,0x06]
# DIS: move.w (6,%pc,%d1.W), %d6
movew pc@(6:b,d1:w),d6
# CHECK: encoding: [0x3c,0x3b,0x12,0x06]
# DIS: move.w (6,%pc,%d1.W*2), %d6
movew pc@(6:b,d1:w:2),d6
# Default Sun widths are long with scale one. Resolved byte displacements use
# the brief form without requiring an explicit :b.
# CHECK: encoding: [0x3c,0x3b,0x18,0x06]
movew pc@(6,d1),d6
# CHECK: encoding: [0x4e,0xfb,0x08,0x00]
jmp (0,%pc,%d0)
# CHECK: encoding: [0x4e,0xfb,0x1a,0x06]
jmp pc@(6:b,d1:l:2)
# JMP brief-index forms carry the same index-width and scale bits.
# CHECK: encoding: [0x4e,0xfb,0x10,0x06]
# DIS: jmp (6,%pc,%d1.W)
jmp pc@(6,d1:w)
# This is the exact operand shape used by the original bitmap source.
# CHECK: encoding: [0x4e,0xfb,0x60,0x02]
jmp pc@(2,d6:w)
# CHECK: encoding: [0x4e,0xfb,0x12,0x06]
# DIS: jmp (6,%pc,%d1.W*2)
jmp pc@(6:b,d1:w:2)
# Canonical syntax keeps its full-format default; :b requests the same brief
# encoding explicitly.
# CHECK: encoding: [0x3c,0x3b,0x1a,0x06]
move.w (6:b,%pc,%d1.l*2),%d6

# An unresolved default-width Sun displacement uses the full long base
# displacement; :b above is required to request a PC8 relocation.
# CHECK: encoding: [0x4e,0xfb,0x1b,0x30,A,A,A,A]
# CHECK: fixup A - offset: 4, value: external_default+2, kind: FK_PCRel_4
jmp pc@(external_default,d1:l:2)

# An explicitly byte-sized unresolved displacement retains PC8 even with the
# scaled index.
# CHECK: encoding: [0x3c,0x3b,0x1a,A]
# CHECK: fixup A - offset: 3, value: external_indexed+1, kind: FK_PCRel_1
movew pc@(external_indexed:b,d1:l:2),d6

# RELOC: R_68K_PC32 external_default 0x2
# RELOC: R_68K_PC8 external_indexed
