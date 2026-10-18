# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -filetype=obj %s -o %t.o
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho \
# RUN:   | FileCheck %s --check-prefix=MACHO

# Symbolic immediate values keep their original relocation widths.
move.b #external_byte,%d0
add.w #external_word+4,%d1
sub.l #external_long,%d2

# ELF-DAG: 0x3 R_68K_8 external_byte 0x0
# ELF-DAG: 0x6 R_68K_16 external_word 0x4
# ELF-DAG: 0xA R_68K_32 external_long 0x0

# Mach-O stores each symbolic immediate addend in its encoded field.
# MACHO: 0000: 103C0000 D27C0004 94BC0000 0000
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x3
# MACHO-DAG: Offset: 0x6
# MACHO-DAG: Offset: 0xA
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 0
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: external_byte
# MACHO-DAG: Symbol: external_word
# MACHO-DAG: Symbol: external_long
