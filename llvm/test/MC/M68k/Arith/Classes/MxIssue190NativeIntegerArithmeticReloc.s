# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC

# Immediate and absolute-long extensions keep their independent fixups.
# ENC: addi.w #_fpsp_addi_imm, %d0
# ENC-SAME: encoding: [0x06,0x40,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_addi_imm, kind: fixup_M68k_Immediate16
addiw #_fpsp_addi_imm,d0

# ENC: subi.b #_fpsp_subi_imm, %d1
# ENC-SAME: encoding: [0x04,0x01,0x00,A]
# ENC-NEXT: {{.*}}fixup A - offset: 3, value: _fpsp_subi_imm, kind: fixup_M68k_Immediate8
subib #_fpsp_subi_imm,d1

# ENC: add.l _fpsp_add_source:l, %d0
# ENC-SAME: encoding: [0xd0,0xb9,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_add_source, kind: FK_Data_4
addl _fpsp_add_source,d0

# ENC: add.w %d0, _fpsp_add_destination:l
# ENC-SAME: encoding: [0xd1,0x79,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_add_destination, kind: FK_Data_4
addw d0,_fpsp_add_destination:l

# The immediate extension precedes the absolute-long effective-address field.
# ENC: andi.l #_fpsp_and_imm, _fpsp_and_destination:l
# ENC-SAME: encoding: [0x02,0xb9,A,A,A,A,B,B,B,B]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_and_imm, kind: fixup_M68k_Immediate32
# ENC-NEXT: {{.*}}fixup B - offset: 6, value: _fpsp_and_destination, kind: FK_Data_4
andil #_fpsp_and_imm,_fpsp_and_destination:l

# ENC: ori.l #_fpsp_or_imm, _fpsp_or_destination:l
# ENC-SAME: encoding: [0x00,0xb9,A,A,A,A,B,B,B,B]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_or_imm, kind: fixup_M68k_Immediate32
# ENC-NEXT: {{.*}}fixup B - offset: 6, value: _fpsp_or_destination, kind: FK_Data_4
oril #_fpsp_or_imm,_fpsp_or_destination:l

# ENC: eori.l #_fpsp_eor_imm, (%sp)
# ENC-SAME: encoding: [0x0a,0x97,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _fpsp_eor_imm, kind: fixup_M68k_Immediate32
eoril #_fpsp_eor_imm,sp@

# RELOC: Relocations [
# RELOC-NEXT: Section (3) .rela.text {
# RELOC-NEXT: 0x2 R_68K_16 _fpsp_addi_imm 0x0
# RELOC-NEXT: 0x7 R_68K_8 _fpsp_subi_imm 0x0
# RELOC-NEXT: 0xA R_68K_32 _fpsp_add_source 0x0
# RELOC-NEXT: 0x10 R_68K_32 _fpsp_add_destination 0x0
# RELOC-NEXT: 0x16 R_68K_32 _fpsp_and_imm 0x0
# RELOC-NEXT: 0x1A R_68K_32 _fpsp_and_destination 0x0
# RELOC-NEXT: 0x20 R_68K_32 _fpsp_or_imm 0x0
# RELOC-NEXT: 0x24 R_68K_32 _fpsp_or_destination 0x0
# RELOC-NEXT: 0x2A R_68K_32 _fpsp_eor_imm 0x0
# RELOC-NEXT: }
# RELOC-NEXT: ]
