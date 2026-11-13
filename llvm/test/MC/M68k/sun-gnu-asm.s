# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -filetype=obj %s -o - \
# RUN:   | llvm-readobj -r - | FileCheck %s --check-prefix=RELOC

# Canonical syntax remains accepted with the same encodings.
# CHECK: encoding: [0x30,0x01]
move.w %d1,%d0
# CHECK: encoding: [0x20,0xc0]
move.l %d0,(%a0)+
# GNU immediate CMP selects the corresponding CMPI encoding.
# CHECK: encoding: [0x0c,0x42,0x00,0x01]
cmp.w #1,%d2

# Original GNU inline assembly uses a fused size suffix and Sun @ addressing.
# CHECK: encoding: [0x30,0x01]
movew %d1,%d0
# CHECK: encoding: [0x20,0xc0]
movel %d0,%a0@+
# CHECK: encoding: [0x20,0x3c,0x00,0x00,0x00,0x01]
movl #1,d0
# CHECK: encoding: [0x70,0x01]
movql #1,d0
# CHECK: encoding: [0x52,0x80]
addql #1,d0
# CHECK: encoding: [0x4e,0x7b,0x88,0x01]
movc a0,vbr
# CHECK: encoding: [0x0e,0x90,0x00,0x00]
movsl a0@,d0
# CHECK: encoding: [0x0e,0x10,0x08,0x00]
movsb d0,a0@

# Original standalone NeXT sources also omit register prefixes and use Sun
# register-indirect, displacement, and predecrement forms.
# CHECK: encoding: [0x30,0x01]
movw d1,d0
# CHECK: encoding: [0x20,0xc0]
movl d0,a0@+
# CHECK: encoding: [0x20,0x2f,0x00,0x04]
movl sp@(4),d0
# CHECK: encoding: [0x2f,0x00]
movl d0,sp@-
# CHECK: encoding: [0x20,0x10]
movl a0@,d0
# CHECK: encoding: [0x20,0x20]
movl a0@-,d0
# locore.s also uses a bare register as the index in a0@(d0:w:4).
# CHECK: encoding: [0x20,0x70,0x04,0x00]
movel a0@(d0:w:4),a0
# The comma form selects the same scaled brief extension.
# CHECK: encoding: [0x20,0x70,0x04,0x00]
movel a0@(0,d0:w:4),a0
# Omitted index width and scale default to long and one; an explicit word
# index changes only the size bit in the brief extension.
# CHECK: encoding: [0x20,0x70,0x18,0x00]
movel a0@(d1),a0
# CHECK: encoding: [0x20,0x70,0x18,0x00]
movel a0@(d1:l),a0
# CHECK: encoding: [0x20,0x70,0x10,0x00]
movel a0@(d1:w),a0
# Other identifiers retain their displacement meaning.
# CHECK: encoding: [0x20,0x28,A,A]
# CHECK: fixup A - offset: 2, value: sun_displacement, kind: FK_Data_2
movel a0@(sun_displacement:w),d0

# Original bm34comp.s arithmetic forms use these unsuffixed word multiply
# mnemonics and Sun effective-address syntax.
# CHECK: encoding: [0xc0,0x5b]
andw a3@+,d0
# CHECK: encoding: [0x46,0xae,0xff,0xe6]
notl a6@(-26)
# CHECK: encoding: [0xc3,0xee,0xff,0xe6]
muls a6@(-26),d1
# CHECK: encoding: [0xc4,0xee,0xff,0xe6]
mulu a6@(-26),d2

# Original code uses Sun's pc@(displacement,index) spelling. An explicit :b
# retains the short PC-index fixup for unresolved displacements.
# CHECK: encoding: [0x4e,0xfb,0x18,0x00]
jmp pc@(0,d1)
# CHECK: encoding: [0x4e,0xfb,0x08,A]
# CHECK: fixup A - offset: 3, value: external_indexed+1, kind: FK_PCRel_1
jmp pc@(external_indexed:b,d0)

# Parsed address EAs select JMP/JSR; unqualified expressions remain branch
# targets and retain the native branch relocation and relaxation path.
# CHECK: encoding: [0x4e,0xd0]
jra a0@
# CHECK: encoding: [0x4e,0x90]
jbsr a0@
# CHECK: encoding: [0x4e,0xd0]
jra (%a0)
# CHECK: encoding: [0x4e,0xa8,0x00,0x04]
jbsr 4(%a0)
# CHECK: encoding: [0x60,A]
# CHECK: fixup A - offset: 1, value: branch_target-1, kind: FK_PCRel_1
jra branch_target
# CHECK: encoding: [0x61,0x00,A,A]
# CHECK: fixup A - offset: 2, value: branch_target, kind: FK_PCRel_2
jbsr branch_target
nop
branch_target:
nop

# Prefixless register parsing is scoped to the legacy dialect. In canonical
# syntax, an unprefixed name matching a register remains a symbol by default.
# CHECK: encoding: [0x30,0x39,A,A,A,A]
# CHECK: fixup A - offset: 2, value: d1, kind: FK_Data_4
move.w d1,%d0

# RELOC: Relocations [
# RELOC: R_68K_PC8 external_indexed
