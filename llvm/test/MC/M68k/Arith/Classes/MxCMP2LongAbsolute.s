# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-objdump --mcpu=M68020 -d %t.macho \
# RUN:   | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s --check-prefix=CPU

# CMP2 is M68020+ (M68000 Family PRM, pp. 4-82–4-83). Its extension-word
# bit 11 is clear; CHK2 sets that bit. These long forms use absolute-long
# bounds symbols and select three distinct data registers.
# The bytes are independently specified by the PRM and GNU m68k opcode table.
# ENC: cmp2.l _cmp2_bounds:l, %d0
# ENC-SAME: encoding: [0x04,0xf9,0x00,0x00,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: _cmp2_bounds, kind: FK_Data_4
cmp2l _cmp2_bounds,d0

# ENC: cmp2.l _cmp2_bounds+4:l, %d3
# ENC-SAME: encoding: [0x04,0xf9,0x30,0x00,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: _cmp2_bounds+4, kind: FK_Data_4
cmp2.l _cmp2_bounds+4,%d3

# ENC: cmp2.l _cmp2_bounds+8:l, %d7
# ENC-SAME: encoding: [0x04,0xf9,0x70,0x00,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: _cmp2_bounds+8, kind: FK_Data_4
cmp2l _cmp2_bounds+8,d7

# Explicitly sized long absolute constants retain the full unsigned address
# range instead of passing through the generic signed-32 address class.
# ENC: cmp2.l $12345678:l, %d3
# ENC-SAME: encoding: [0x04,0xf9,0x30,0x00,0x12,0x34,0x56,0x78]
cmp2.l 0x12345678:l,%d3

# ELF-DAG: 0x4 R_68K_32 _cmp2_bounds 0x0
# ELF-DAG: 0xC R_68K_32 _cmp2_bounds 0x4
# ELF-DAG: 0x14 R_68K_32 _cmp2_bounds 0x8

# MACHO: 0000: 04F90000 00000000 04F93000 00000004
# MACHO-NEXT: 0010: 04F97000 00000008
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x4
# MACHO-DAG: Offset: 0xC
# MACHO-DAG: Offset: 0x14
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: _cmp2_bounds

# Object decoding preserves CMP2's selector word and absolute-long source.
# DIS: cmp2.l $0:l, %d0
# DIS: cmp2.l $4:l, %d3
# DIS: cmp2.l $8:l, %d7
# DIS: cmp2.l $12345678:l, %d3

# CPU-COUNT-4: error: instruction requires a CPU feature not currently enabled
