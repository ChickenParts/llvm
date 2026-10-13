# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.elf | FileCheck %s --check-prefix=ELF

# A label difference is already a displacement from the PC base chosen by the
# source. It must not be relocated or adjusted by the address of its field.
# Padding makes an accidental PC-relative reinterpretation fail visibly.
# MACHO: 0120: 00000000 00000000 00000000 3C3B1A06
# MACHO: 0130: 4EFB6002 00024E75 3C3B1A{{[0-9A-F][0-9A-F]}}
# ELF: 0120: 00000000 00000000 00000000 3C3B1A06
# ELF: 0130: 4EFB6002 00024E75 3C3B1A{{[0-9A-F][0-9A-F]}}

# The single-symbol control is a true PC target and retains its relocation.
# MACHO: Relocations [
# MACHO-NOT: Offset: 0x12F
# MACHO: Offset: 0x13B
# MACHO: PCRel: 1
# MACHO: Type: GENERIC_RELOC_VANILLA
# MACHO: Symbol: external_indexed
# MACHO-NOT: Relocation {
# MACHO: ]
# ELF: Relocations [
# ELF-NOT: Offset: 0x12F
# ELF: Offset: 0x13B
# ELF: Type: R_68K_PC8 (6)
# ELF: Symbol: external_indexed
# ELF: Addend: 0x1
# ELF-NOT: Relocation {
# ELF: ]

.text
.space 300
LI51:
        movew pc@(L51-LI51-2:b,d1:l:2),d6
        jmp pc@(2,d6:w)
L51:
        .word L17-L51
L17:
        rts
        movew pc@(external_indexed:b,d1:l:2),d6
