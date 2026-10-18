# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: llvm-objdump --mcpu=M68040 -d %t.macho | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68040 -d --no-show-raw-insn %t.macho \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:       -motorola-integers \
# RUN:       -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

# Integer-long FMOVE from absolute-long memory uses coprocessor format 000.
# The bytes follow Motorola M68000 Family PRM, FMOVE data register format:
# opcode f239, extension 4000 | (FPdst << 7), then a 32-bit address.
# ENC: fmove.l $12345678:l, %fp0
# ENC-SAME: encoding: [0xf2,0x39,0x40,0x00,0x12,0x34,0x56,0x78]
fmovel 0x12345678:l,fp0

# A large unqualified constant defaults to absolute-long, and the explicit
# suffix keeps a small constant absolute-long as well.
# ENC: fmove.l $80000000:l, %fp1
# ENC-SAME: encoding: [0xf2,0x39,0x40,0x80,0x80,0x00,0x00,0x00]
fmove.l 0x80000000, %fp1
# ENC: fmove.l $5:l, %fp2
# ENC-SAME: encoding: [0xf2,0x39,0x41,0x00,0x00,0x00,0x00,0x05]
fmovel 5:l,fp2
# The absolute-long address field accepts the full unsigned 32-bit range.
# ENC: fmove.l $ffffffff:l, %fp3
# ENC-SAME: encoding: [0xf2,0x39,0x41,0x80,0xff,0xff,0xff,0xff]
fmovel 0xffffffff:l,fp3

# Keep the original NeXT spelling and its full 32-bit symbol fixup.
# ENC: fmove.l _fpu_version:l, %fp0
# ENC-SAME: encoding: [0xf2,0x39,0x40,0x00,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_version, kind: FK_Data_4
fmovel _fpu_version,fp0

# Symbol addends remain attached to the absolute-long data fixup.
# ENC: fmove.l _fpu_version+4:l, %fp1
# ENC-SAME: encoding: [0xf2,0x39,0x40,0x80,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_version+4, kind: FK_Data_4
fmovel _fpu_version+4,fp1

# The Mach-O object carries relocations at the address fields, after the
# four-byte FMOVE opcode/extension. The addend remains in the data word.
# MACHO: RelocationCount: 2
# MACHO: 0000: F2394000 12345678 F2394080 80000000
# MACHO-NEXT: 0010: F2394100 00000005 F2394180 FFFFFFFF
# MACHO-NEXT: 0020: F2394000 00000000 F2394080 00000004
# MACHO: Relocations [
# MACHO-DAG: Offset: 0x24
# MACHO-DAG: Offset: 0x2C
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 2
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: _fpu_version
# MACHO-DAG: Symbol: _fpu_version

# Object disassembly and canonical reassembly preserve the absolute-long
# addressing mode and its FMOVE extension bits.
# DIS: fmove.l $12345678:l, %fp0
# DIS: fmove.l $80000000:l, %fp1
# DIS: fmove.l $5:l, %fp2
# DIS: fmove.l $ffffffff:l, %fp3
# DIS: fmove.l $0:l, %fp0
# DIS: fmove.l $4:l, %fp1
# ROUNDTRIP: fmove.l $12345678:l, %fp0
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x40,0x00,0x12,0x34,0x56,0x78]
# ROUNDTRIP: fmove.l $80000000:l, %fp1
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x40,0x80,0x80,0x00,0x00,0x00]
# ROUNDTRIP: fmove.l $5:l, %fp2
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x41,0x00,0x00,0x00,0x00,0x05]
# ROUNDTRIP: fmove.l $ffffffff:l, %fp3
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x41,0x80,0xff,0xff,0xff,0xff]
# ROUNDTRIP: fmove.l $0:l, %fp0
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x40,0x00,0x00,0x00,0x00,0x00]
# ROUNDTRIP: fmove.l $4:l, %fp1
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x40,0x80,0x00,0x00,0x00,0x04]

.text
.globl _fpu_version
