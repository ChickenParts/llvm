# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -filetype=obj %s -o %t.elf
# RUN: llvm-readobj -r %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations \
# RUN:   --expand-relocs %t.macho | FileCheck %s --check-prefix=MACHO

# Bare symbols default to absolute-long. Explicit :w retains a 16-bit
# relocation, and symbol addends remain part of the fixup.
# ENC: tas global_lock:l
# ENC-SAME: encoding: [0x4a,0xf9,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: global_lock, kind: FK_Data_4
tas global_lock
# ENC: tas global_lock+4:l
# ENC-SAME: encoding: [0x4a,0xf9,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: global_lock+4, kind: FK_Data_4
tas global_lock+4
# ENC: tas global_word:w
# ENC-SAME: encoding: [0x4a,0xf8,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: global_word, kind: FK_Data_2
tas global_word:w
# ENC: tas global_word+2:w
# ENC-SAME: encoding: [0x4a,0xf8,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: global_word+2, kind: FK_Data_2
tas global_word+2:w

# ELF relocations preserve the absolute field widths and symbol addends.
# ELF: R_68K_32 global_lock 0x0
# ELF: R_68K_32 global_lock 0x4
# ELF: R_68K_16 global_word 0x0
# ELF: R_68K_16 global_word 0x2

# Mach-O stores addends in the relocated address fields.
# MACHO: RelocationCount: 4
# MACHO: 0000: 4AF90000 00004AF9 00000004 4AF80000
# MACHO-NEXT: 0010: 4AF80002
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x2
# MACHO-DAG: Offset: 0x8
# MACHO-DAG: Offset: 0xE
# MACHO-DAG: Offset: 0x12
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 1
# MACHO-DAG: Symbol: global_lock (0)
# MACHO-DAG: Symbol: global_lock (0)
# MACHO-DAG: Symbol: global_word (1)
# MACHO-DAG: Symbol: global_word (1)

.globl global_lock, global_word
