# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.elf | FileCheck %s --check-prefix=ELF

# The original NeXT Sun assembler accepts :l on an immediate expression. The
# MOVE opcode chooses the encoded immediate width, so this annotation must
# produce the same bytes and relocations as canonical MOVE.L syntax.
# ENC: move.l #external_width, %a0 {{.*}}encoding: [0x20,0x7c,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: external_width, kind: fixup_M68k_Immediate32
movel #external_width:l,a0
# ENC: move.l #external_width, %a0 {{.*}}encoding: [0x20,0x7c,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: external_width, kind: fixup_M68k_Immediate32
move.l #external_width,%a0

# A data-register destination has the same long immediate field width.
# ENC: move.l #external_width, %d0 {{.*}}encoding: [0x20,0x3c,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: external_width, kind: fixup_M68k_Immediate32
movel #external_width:l,d0
# ENC: move.l #external_width, %d0 {{.*}}encoding: [0x20,0x3c,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: external_width, kind: fixup_M68k_Immediate32
move.l #external_width,%d0

# Constant expressions retain MOVE.L's 32-bit encoding as well.
# ENC: move.l #305419896, %d0 {{.*}}encoding: [0x20,0x3c,0x12,0x34,0x56,0x78]
movel #0x12345678:l,d0
# ENC: move.l #305419896, %d0 {{.*}}encoding: [0x20,0x3c,0x12,0x34,0x56,0x78]
move.l #0x12345678,%d0

# MACHO: RelocationCount: 4
# MACHO: 0000: 207C0000 0000207C 00000000 203C0000
# MACHO-NEXT: 0010: 0000203C 00000000 203C1234 5678203C
# MACHO-NEXT: 0020: 12345678
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x2
# MACHO-DAG: Offset: 0x8
# MACHO-DAG: Offset: 0xE
# MACHO-DAG: Offset: 0x14
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: external_width
# MACHO-DAG: Symbol: external_width
# MACHO-DAG: Symbol: external_width
# MACHO-DAG: Symbol: external_width
# MACHO: ]

# ELF: 0000: 207C0000 0000207C 00000000 203C0000
# ELF-NEXT: 0010: 0000203C 00000000 203C1234 5678203C
# ELF-NEXT: 0020: 12345678
# ELF: Relocations [
# ELF: Offset: 0x2
# ELF: Type: R_68K_32 (1)
# ELF-NEXT: Symbol: external_width (1)
# ELF-NEXT: Addend: 0x0
# ELF: Offset: 0x8
# ELF: Type: R_68K_32 (1)
# ELF-NEXT: Symbol: external_width (1)
# ELF-NEXT: Addend: 0x0
# ELF: Offset: 0xE
# ELF: Type: R_68K_32 (1)
# ELF-NEXT: Symbol: external_width (1)
# ELF-NEXT: Addend: 0x0
# ELF: Offset: 0x14
# ELF: Type: R_68K_32 (1)
# ELF-NEXT: Symbol: external_width (1)
# ELF-NEXT: Addend: 0x0

.globl external_width
