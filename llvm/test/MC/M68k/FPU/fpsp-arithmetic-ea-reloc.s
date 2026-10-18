# RUN: llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ELF-ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
# RUN:   -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf \
# RUN:   | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=MACHO-ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho \
# RUN:   | FileCheck %s --check-prefix=MACHO

# ELF and Mach-O preserve the source symbol names and addends.
# ELF-ENC: fadd.d fpsp_abs_addend+4:l, %fp2
# ELF-ENC-SAME: encoding: [0xf2,0x39,0x55,0x22,A,A,A,A]
# ELF-ENC-NEXT: fixup A - offset: 4, value: fpsp_abs_addend+4, kind: FK_Data_4
faddd fpsp_abs_addend+4,fp2

# ELF-ENC: fsub.s #fpsp_imm_addend+8, %fp1
# ELF-ENC-SAME: encoding: [0xf2,0x3c,0x44,0xa8,A,A,A,A]
# ELF-ENC-NEXT: fixup A - offset: 4, value: fpsp_imm_addend+8, kind: fixup_M68k_Immediate32
fsub.s #fpsp_imm_addend+8, %fp1

# FCMP accepts a symbolic single-format source with the legacy spelling.
# ELF-ENC: fcmp.s fpsp_cmp_addend+12:l, %fp0
# ELF-ENC-SAME: encoding: [0xf2,0x39,0x44,0x38,A,A,A,A]
# ELF-ENC-NEXT: fixup A - offset: 4, value: fpsp_cmp_addend+12, kind: FK_Data_4
fcmps fpsp_cmp_addend+12,fp0

# ELF-DAG: R_68K_32 fpsp_abs_addend 0x4
# ELF-DAG: R_68K_32 fpsp_imm_addend 0x8
# ELF-DAG: R_68K_32 fpsp_cmp_addend 0xC

# MACHO-ENC: fadd.d fpsp_abs_addend+4:l, %fp2
# MACHO-ENC-SAME: encoding: [0xf2,0x39,0x55,0x22,A,A,A,A]
# MACHO-ENC-NEXT: fixup A - offset: 4, value: fpsp_abs_addend+4, kind: FK_Data_4
# MACHO-ENC: fsub.s #fpsp_imm_addend+8, %fp1
# MACHO-ENC-SAME: encoding: [0xf2,0x3c,0x44,0xa8,A,A,A,A]
# MACHO-ENC-NEXT: fixup A - offset: 4, value: fpsp_imm_addend+8, kind: fixup_M68k_Immediate32
# MACHO-ENC: fcmp.s fpsp_cmp_addend+12:l, %fp0
# MACHO-ENC-SAME: encoding: [0xf2,0x39,0x44,0x38,A,A,A,A]
# MACHO-ENC-NEXT: fixup A - offset: 4, value: fpsp_cmp_addend+12, kind: FK_Data_4

# MACHO: 0000: F2395522 00000004 F23C44A8 00000008
# MACHO: 0010: F2394438 0000000C
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x4
# MACHO-DAG: Offset: 0xC
# MACHO-DAG: Offset: 0x14
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Symbol: fpsp_abs_addend
# MACHO-DAG: Symbol: fpsp_imm_addend
# MACHO-DAG: Symbol: fpsp_cmp_addend
