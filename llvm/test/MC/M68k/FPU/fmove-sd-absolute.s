# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-objdump -s --section=__text %t.macho \
# RUN:   | FileCheck %s --check-prefix=NOFPU-BYTES
# RUN: llvm-objdump --mcpu=M68000 -d --no-show-raw-insn %t.macho \
# RUN:   | sed '/file format/d' \
# RUN:   | FileCheck %s --check-prefix=NOFPU-DIS --implicit-check-not=fmove
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-objdump --mcpu=M68040 -d %t.macho | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68040 -d --no-show-raw-insn %t.macho \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:       -motorola-integers -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

# Format 001 transfers a single and format 101 transfers a double. The
# absolute address extension may be independently short or long in either
# direction; the FP register number is carried in the FMOVE extension word.
# ENC: fmove.s $1234:w, %fp0
# ENC-SAME: encoding: [0xf2,0x38,0x44,0x00,0x12,0x34]
# DIS: fmove.s $1234:w, %fp0
# ROUNDTRIP: fmove.s $1234:w, %fp0
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x44,0x00,0x12,0x34]
fmoves 0x1234:w,fp0

# ENC: fmove.s $12345678:l, %fp1
# ENC-SAME: encoding: [0xf2,0x39,0x44,0x80,0x12,0x34,0x56,0x78]
# DIS: fmove.s $12345678:l, %fp1
# ROUNDTRIP: fmove.s $12345678:l, %fp1
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x44,0x80,0x12,0x34,0x56,0x78]
fmove.s 0x12345678:l, %fp1

# ENC: fmove.s %fp2, $1234:w
# ENC-SAME: encoding: [0xf2,0x38,0x65,0x00,0x12,0x34]
# DIS: fmove.s %fp2, $1234:w
# ROUNDTRIP: fmove.s %fp2, $1234:w
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x65,0x00,0x12,0x34]
fmove.s %fp2, 0x1234:w

# ENC: fmove.s %fp3, $12345678:l
# ENC-SAME: encoding: [0xf2,0x39,0x65,0x80,0x12,0x34,0x56,0x78]
# DIS: fmove.s %fp3, $12345678:l
# ROUNDTRIP: fmove.s %fp3, $12345678:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x65,0x80,0x12,0x34,0x56,0x78]
fmove.s %fp3, 0x12345678:l

# ENC: fmove.d $1234:w, %fp4
# ENC-SAME: encoding: [0xf2,0x38,0x56,0x00,0x12,0x34]
# DIS: fmove.d $1234:w, %fp4
# ROUNDTRIP: fmove.d $1234:w, %fp4
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x56,0x00,0x12,0x34]
fmove.d 0x1234:w, %fp4

# ENC: fmove.d $12345678:l, %fp5
# ENC-SAME: encoding: [0xf2,0x39,0x56,0x80,0x12,0x34,0x56,0x78]
# DIS: fmove.d $12345678:l, %fp5
# ROUNDTRIP: fmove.d $12345678:l, %fp5
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x56,0x80,0x12,0x34,0x56,0x78]
fmove.d 0x12345678:l, %fp5

# ENC: fmove.d %fp6, $1234:w
# ENC-SAME: encoding: [0xf2,0x38,0x77,0x00,0x12,0x34]
# DIS: fmove.d %fp6, $1234:w
# ROUNDTRIP: fmove.d %fp6, $1234:w
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x77,0x00,0x12,0x34]
fmoved fp6,0x1234:w

# ENC: fmove.d %fp7, $12345678:l
# ENC-SAME: encoding: [0xf2,0x39,0x77,0x80,0x12,0x34,0x56,0x78]
# DIS: fmove.d %fp7, $12345678:l
# DIS: fmove.s $2:w, %fp0
# DIS: fmove.s %fp1, $4:l
# DIS: fmove.d $2:w, %fp2
# DIS: fmove.d %fp3, $8:l
# ROUNDTRIP: fmove.d %fp7, $12345678:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x77,0x80,0x12,0x34,0x56,0x78]
fmove.d %fp7, 0x12345678:l

# Absolute width and symbol addends survive the assembler's fixups for all
# added S/D directions. The code/address format in the opcode is independent
# of the width selected by the explicit :w or :l suffix.
# ENC: fmove.s _fpu_s_word+2:w, %fp0
# ENC-SAME: encoding: [0xf2,0x38,0x44,0x00,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_s_word+2, kind: FK_Data_2
fmoves _fpu_s_word+2:w,fp0

# ENC: fmove.s %fp1, _fpu_s_long+4:l
# ENC-SAME: encoding: [0xf2,0x39,0x64,0x80,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_s_long+4, kind: FK_Data_4
fmove.s %fp1, _fpu_s_long+4:l

# ENC: fmove.d _fpu_d_word+2:w, %fp2
# ENC-SAME: encoding: [0xf2,0x38,0x55,0x00,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_d_word+2, kind: FK_Data_2
fmove.d _fpu_d_word+2:w, %fp2

# ENC: fmove.d %fp3, _fpu_d_long+8:l
# ENC-SAME: encoding: [0xf2,0x39,0x75,0x80,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_d_long+8, kind: FK_Data_4
fmoved fp3,_fpu_d_long+8:l

# Relocated section disassembly keeps the encoded addends and address widths.
# ROUNDTRIP: fmove.s $2:w, %fp0
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x44,0x00,0x00,0x02]
# ROUNDTRIP: fmove.s %fp1, $4:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x64,0x80,0x00,0x00,0x00,0x04]
# ROUNDTRIP: fmove.d $2:w, %fp2
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x55,0x00,0x00,0x02]
# ROUNDTRIP: fmove.d %fp3, $8:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x75,0x80,0x00,0x00,0x00,0x08]

# ELF relocations retain the absolute field widths and addends.
# ELF-DAG: R_68K_16 _fpu_s_word 0x2
# ELF-DAG: R_68K_32 _fpu_s_long 0x4
# ELF-DAG: R_68K_16 _fpu_d_word 0x2
# ELF-DAG: R_68K_32 _fpu_d_long 0x8

# Mach-O keeps each addend in its absolute address field.
# NOFPU-BYTES: Contents of section __TEXT,__text:
# NOFPU-BYTES-NEXT: 0000 f2384400 1234f239 44801234 5678f238
# NOFPU-BYTES-NEXT: 0010 65001234 f2396580 12345678 f2385600
# NOFPU-BYTES-NEXT: 0020 1234f239 56801234 5678f238 77001234
# NOFPU-BYTES-NEXT: 0030 f2397780 12345678 f2384400 0002f239
# NOFPU-BYTES-NEXT: 0040 64800000 0004f238 55000002 f2397580
# NOFPU-BYTES-NEXT: 0050 00000008
# NOFPU-DIS: Disassembly of section __TEXT,__text:
# NOFPU-DIS: <__text>:
# MACHO: 0000: F2384400 1234F239 44801234 5678F238
# MACHO: 0010: 65001234 F2396580 12345678 F2385600
# MACHO: 0020: 1234F239 56801234 5678F238 77001234
# MACHO: 0030: F2397780 12345678 F2384400 0002F239
# MACHO: 0040: 64800000 0004F238 55000002 F2397580
# MACHO: 0050: 00000008
# MACHO-DAG: Offset: 0x3C
# MACHO-DAG: Offset: 0x42
# MACHO-DAG: Offset: 0x4A
# MACHO-DAG: Offset: 0x50
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: _fpu_s_word
# MACHO-DAG: Symbol: _fpu_s_long
# MACHO-DAG: Symbol: _fpu_d_word
# MACHO-DAG: Symbol: _fpu_d_long

.globl _fpu_s_word, _fpu_s_long, _fpu_d_word, _fpu_d_long
