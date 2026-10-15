# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -filetype=obj %s -o - | llvm-readobj -r - \
# RUN:   | FileCheck %s --check-prefix=RELOC

# Flat, singly grouped, and nested symbol expressions keep the same absolute
# long relocation and preserve their addends.
# ENC: fixup A - offset: 2, value: external_absolute, kind: FK_Data_4
move.l external_absolute,%d0
# ENC: fixup A - offset: 2, value: external_absolute+0, kind: FK_Data_4
move.l (external_absolute+0),%d0
# ENC: fixup A - offset: 2, value: external_absolute+4+8, kind: FK_Data_4
move.l ((external_absolute+4)+8),%d0

# RELOC: 0x2 R_68K_32 external_absolute 0x0
# RELOC: 0x8 R_68K_32 external_absolute 0x0
# RELOC: 0xE R_68K_32 external_absolute 0xC
