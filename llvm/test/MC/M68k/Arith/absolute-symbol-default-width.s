# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.o
# RUN: llvm-readobj --relocations --expand-relocs %t.o \
# RUN:   | FileCheck %s --check-prefix=RELOC

# Relocatable absolute symbols default to long across paired effective-address
# forms. A small numeric address keeps the compact absolute-short encoding,
# while :w remains an explicit short.
# ENC: eor.l %d0, local_target:l
# ENC-SAME: encoding: [0xb1,0xb9,A,A,A,A]
# ENC-NEXT: fixup A - offset: 2, value: local_target, kind: FK_Data_4
# ENC: or.l %d2, local_target:l
# ENC-SAME: encoding: [0x85,0xb9,A,A,A,A]
# ENC-NEXT: fixup A - offset: 2, value: local_target, kind: FK_Data_4
# ENC: and.l %d3, local_target:l
# ENC-SAME: encoding: [0xc7,0xb9,A,A,A,A]
# ENC-NEXT: fixup A - offset: 2, value: local_target, kind: FK_Data_4
# ENC: adda.w local_target:l, %a0
# ENC-SAME: encoding: [0xd0,0xf9,A,A,A,A]
# ENC-NEXT: fixup A - offset: 2, value: local_target, kind: FK_Data_4
# ENC: eor.l %d1, explicit_short:w
# ENC-SAME: encoding: [0xb3,0xb8,A,A]
# ENC-NEXT: fixup A - offset: 2, value: explicit_short, kind: FK_Data_2
# ENC: or.l %d4, explicit_short:w
# ENC-SAME: encoding: [0x89,0xb8,A,A]
# ENC-NEXT: fixup A - offset: 2, value: explicit_short, kind: FK_Data_2
# ENC: adda.w explicit_short:w, %a1
# ENC-SAME: encoding: [0xd2,0xf8,A,A]
# ENC-NEXT: fixup A - offset: 2, value: explicit_short, kind: FK_Data_2
# ENC: eor.l %d5, $1234:w
# ENC-SAME: encoding: [0xbb,0xb8,0x12,0x34]
# ENC: or.l %d6, $1234:w
# ENC-SAME: encoding: [0x8d,0xb8,0x12,0x34]
# Mach-O lists these relocations in descending address order: the three
# explicit short symbols, followed by the four default-long symbols.
# RELOC: Relocation {
# RELOC: Length: 1
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 1
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 1
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 2
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 2
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 2
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)
# RELOC: Relocation {
# RELOC: Length: 2
# RELOC: Type: GENERIC_RELOC_VANILLA (0)
# RELOC: Section: __data (2)

eorl %d0, local_target
orl %d2, local_target
andl %d3, local_target
addaw local_target, %a0
eorl %d1, explicit_short:w
orl %d4, explicit_short:w
addaw explicit_short:w, %a1
eorl %d5, 0x1234
orl %d6, 0x1234

.section __DATA,__data
local_target:
  .long 0
explicit_short:
  .long 0
