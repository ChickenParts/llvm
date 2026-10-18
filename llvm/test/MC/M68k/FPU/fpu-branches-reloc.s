# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ELF-ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf \
# RUN:   | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=MACHO-ENC
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 \
# RUN:   -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO

# Word and long symbolic targets use native PC-relative relocations in both
# supported object formats. The PC base for each field is opcode + 2.
# ELF-ENC: fbge.w external_fbcc_word
# ELF-ENC-SAME: encoding: [0xf2,0x93,A,A]
# ELF-ENC-NEXT: fixup A - offset: 2, value: external_fbcc_word, kind: FK_PCRel_2
fbge.w external_fbcc_word
# ELF-ENC: fbge.l external_fbcc_long
# ELF-ENC-SAME: encoding: [0xf2,0xd3,A,A,A,A]
# ELF-ENC-NEXT: fixup A - offset: 2, value: external_fbcc_long, kind: FK_PCRel_4
fbge.l external_fbcc_long

# ELF: 0x2 R_68K_PC16 external_fbcc_word 0x0
# ELF: 0x6 R_68K_PC32 external_fbcc_long 0x0

# MACHO-ENC: fbge.w external_fbcc_word
# MACHO-ENC-SAME: encoding: [0xf2,0x93,A,A]
# MACHO-ENC-NEXT: fixup A - offset: 2, value: external_fbcc_word, kind: FK_PCRel_2
# MACHO-ENC: fbge.l external_fbcc_long
# MACHO-ENC-SAME: encoding: [0xf2,0xd3,A,A,A,A]
# MACHO-ENC-NEXT: fixup A - offset: 2, value: external_fbcc_long, kind: FK_PCRel_4

# MACHO: SectionData (
# Mach-O keeps the PC-relative implicit addends in the relocation fields.
# MACHO: 0000: F293FFFE F2D3FFFF FFFA
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x2
# MACHO-DAG: Offset: 0x6
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Symbol: external_fbcc_word
# MACHO-DAG: Symbol: external_fbcc_long
