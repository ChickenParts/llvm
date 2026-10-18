# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-objdump --mcpu=M68000 -d %t.elf | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68000 -d --no-show-raw-insn %t.elf \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:       -motorola-integers -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

# The legacy AND spelling accepts an unqualified absolute-long source. Explicit
# absolute widths and addends retain their relocation widths independently of
# the byte/word/long data operation.
# ENC: and.l _intr_mask:l, %d0
# ENC-SAME: encoding: [0xc0,0xb9,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _intr_mask, kind: FK_Data_4
andl _intr_mask,d0
# ENC: and.b _byte_mask+1:l, %d1
# ENC-SAME: encoding: [0xc2,0x39,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _byte_mask+1, kind: FK_Data_4
andb _byte_mask+1:l,d1
# ENC: and.w _word_mask+2:w, %d2
# ENC-SAME: encoding: [0xc4,0x78,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _word_mask+2, kind: FK_Data_2
andw _word_mask+2:w,d2
# ENC: and.l _long_mask+4:l, %d3
# ENC-SAME: encoding: [0xc6,0xb9,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _long_mask+4, kind: FK_Data_4
andl _long_mask+4:l,d3
# A short absolute address is also independent of the data operation width.
# ENC: and.l _short_mask+2:w, %d4
# ENC-SAME: encoding: [0xc8,0xb8,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: _short_mask+2, kind: FK_Data_2
andl _short_mask+2:w,d4

# Unqualified constants use abs.W only for signed 16-bit values. Explicit
# absolute widths accept their full encoded signed/unsigned ranges.
# ENC: and.b $ffffffffffff8000:w, %d0
# ENC-SAME: encoding: [0xc0,0x38,0x80,0x00]
andb -32768,d0
# ENC: and.w $7fff:w, %d1
# ENC-SAME: encoding: [0xc2,0x78,0x7f,0xff]
andw 32767,d1
# ENC: and.l $8000:l, %d2
# ENC-SAME: encoding: [0xc4,0xb9,0x00,0x00,0x80,0x00]
andl 32768,d2
# ENC: and.b $ffff:w, %d3
# ENC-SAME: encoding: [0xc6,0x38,0xff,0xff]
andb 0xffff:w,d3
# Values below the signed 16-bit range default to absolute-long.
# ENC: and.l $ffffffffffff7fff:l, %d4
# ENC-SAME: encoding: [0xc8,0xb9,0xff,0xff,0x7f,0xff]
andl -32769,d4
# The explicit absolute-long range includes the unsigned 32-bit maximum.
# ENC: and.l $ffffffff:l, %d5
# ENC-SAME: encoding: [0xca,0xb9,0xff,0xff,0xff,0xff]
andl 0xffffffff:l,d5

# Existing immediate and PC-relative sources remain legal for AND on M68000.
# ENC: and.l #1, %d0
# ENC-SAME: encoding: [0xc0,0xbc,0x00,0x00,0x00,0x01]
andl #1,d0
# ENC: and.l (0,%pc), %d1
# ENC-SAME: encoding: [0xc2,0xba,0x00,0x00]
andl (0,pc),d1

# ELF relocations preserve absolute source width and symbol addends.
# ELF-DAG: R_68K_32 _intr_mask 0x0
# ELF-DAG: R_68K_32 _byte_mask 0x1
# ELF-DAG: R_68K_16 _word_mask 0x2
# ELF-DAG: R_68K_32 _long_mask 0x4
# ELF-DAG: R_68K_16 _short_mask 0x2

# Mach-O records the same widths, offsets, and addends in the address fields.
# MACHO: RelocationCount: 5
# MACHO: 0000: C0B90000 0000C239 00000001 C4780002
# MACHO-NEXT: 0010: C6B90000 0004C8B8 0002C038 8000C278
# MACHO-NEXT: 0020: 7FFFC4B9 00008000 C638FFFF C8B9FFFF
# MACHO-NEXT: 0030: 7FFFCAB9 FFFFFFFF C0BC0000 0001C2BA
# MACHO-NEXT: 0040: 0000
# MACHO-DAG: Offset: 0x2
# MACHO-DAG: Offset: 0x8
# MACHO-DAG: Offset: 0xE
# MACHO-DAG: Offset: 0x12
# MACHO-DAG: Offset: 0x18
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 1
# MACHO-DAG: Symbol: _intr_mask
# MACHO-DAG: Symbol: _byte_mask
# MACHO-DAG: Symbol: _word_mask
# MACHO-DAG: Symbol: _long_mask
# MACHO-DAG: Symbol: _short_mask

# Object disassembly and reassembly retain explicit absolute widths.
# DIS: and.b $8000:w, %d0
# DIS: and.w $7fff:w, %d1
# DIS: and.l $8000:l, %d2
# DIS: and.b $ffff:w, %d3
# DIS: and.l $ffff7fff:l, %d4
# DIS: and.l $ffffffff:l, %d5
# ROUNDTRIP: and.b $8000:w, %d0
# ROUNDTRIP-SAME: encoding: [0xc0,0x38,0x80,0x00]
# ROUNDTRIP: and.w $7fff:w, %d1
# ROUNDTRIP-SAME: encoding: [0xc2,0x78,0x7f,0xff]
# ROUNDTRIP: and.l $8000:l, %d2
# ROUNDTRIP-SAME: encoding: [0xc4,0xb9,0x00,0x00,0x80,0x00]
# ROUNDTRIP: and.l $ffffffff:l, %d5
# ROUNDTRIP-SAME: encoding: [0xca,0xb9,0xff,0xff,0xff,0xff]

.globl _intr_mask, _byte_mask, _word_mask, _long_mask, _short_mask
