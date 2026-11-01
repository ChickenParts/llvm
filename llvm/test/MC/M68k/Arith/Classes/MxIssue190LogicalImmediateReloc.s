# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o - \
# RUN:   | llvm-readobj -r - | FileCheck %s --check-prefix=RELOC

# Logical immediate relocations retain their encoded byte, word, and long
# widths. An unresolved expression remains valid for the bounded match class.
# ENC: andi.b #_logical_imm8, %d0
# ENC-SAME: encoding: [0x02,0x00,0x00,A]
# ENC-NEXT: {{.*}}fixup A - offset: 3, value: _logical_imm8, kind: fixup_M68k_Immediate8
andib #_logical_imm8,d0

# ENC: andi.w #_logical_imm16, %d1
# ENC-SAME: encoding: [0x02,0x41,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _logical_imm16, kind: fixup_M68k_Immediate16
andiw #_logical_imm16,d1

# ENC: andi.l #_logical_imm32, %d2
# ENC-SAME: encoding: [0x02,0x82,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _logical_imm32, kind: fixup_M68k_Immediate32
andil #_logical_imm32,d2

# The displacement fixup follows the immediate extension and remains word wide.
# ENC: ori.l #1, (_logical_disp,%a2)
# ENC-SAME: encoding: [0x00,0xaa,0x00,0x00,0x00,0x01,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 6, value: _logical_disp, kind: FK_Data_2
oril #1,_logical_disp(a2)

# RELOC: R_68K_8 _logical_imm8 0x0
# RELOC: R_68K_16 _logical_imm16 0x0
# RELOC: R_68K_32 _logical_imm32 0x0
# RELOC: R_68K_16 _logical_disp 0x0
