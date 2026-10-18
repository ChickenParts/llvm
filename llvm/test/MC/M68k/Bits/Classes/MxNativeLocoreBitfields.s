# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68020 %t.o | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68020 %t.o | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' | llvm-mc -triple=m68k -mcpu=M68020 -motorola-integers -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=RELOC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s -o %t.macho
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs %t.macho | FileCheck %s --check-prefix=MACHO
# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
# RUN: llvm-objdump -d --mcpu=M68000 --start-address=0 --stop-address=4 %t.o | FileCheck %s --check-prefix=PRE20

.text

# M68020 bit-field operations use the operation-specific opcode followed by
# the selector extension word.
# ENC: bfclr (%a1){%d1:1}
# ENC-SAME: encoding: [0xec,0xd1,0x08,0x41]
bfclr (%a1){%d1:#1}
# ENC: bfset (%a3){%d4:2}
# ENC-SAME: encoding: [0xee,0xd3,0x09,0x02]
bfset (%a3){%d4:#2}

# BFFFO has the EDC0 operation field. These static selectors distinguish it
# from BFEXTU, whose operation field is E9C0.
# ENC: bfffo %d0{18:12}, %d1
# ENC-SAME: encoding: [0xed,0xc0,0x14,0x8c]
bfffo %d0{#18:#12}, %d1
# ENC: bfffo %d0{17:2}, %d2
# ENC-SAME: encoding: [0xed,0xc0,0x24,0x42]
bfffo %d0{#17:#2}, %d2
# ENC: bfffo %d0{17:1}, %d1
# ENC-SAME: encoding: [0xed,0xc0,0x14,0x41]
bfffo %d0{#17:#1}, %d1
# ENC: bfffo %d0{2:12}, %d1
# ENC-SAME: encoding: [0xed,0xc0,0x10,0x8c]
bfffo %d0{#2:#12}, %d1
# ENC: bfffo %d0{0:2}, %d1
# ENC-SAME: encoding: [0xed,0xc0,0x10,0x02]
bfffo %d0{#0:#2}, %d1

# Unqualified absolute-long symbols use a 32-bit relocation after the selector
# word; addends stay attached to the address expression.
.globl external_absolute
# ENC: bfffo external_absolute+4:l{0:6}, %d0
# ENC-SAME: encoding: [0xed,0xf9,0x00,0x06,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: external_absolute+4, kind: FK_Data_4
bfffo external_absolute+4{#0:#6}, %d0

# A numeric absolute-long address retains its long EA on disassembly.
# ENC: bfffo $12345678:l{0:6}, %d0
# ENC-SAME: encoding: [0xed,0xf9,0x00,0x06,0x12,0x34,0x56,0x78]
bfffo 0x12345678:l{#0:#6}, %d0

# DIS: bfclr (%a1){%d1:1}
# DIS: bfset (%a3){%d4:2}
# DIS: bfffo %d0{18:12}, %d1
# DIS: bfffo %d0{17:2}, %d2
# DIS: bfffo %d0{17:1}, %d1
# DIS: bfffo %d0{2:12}, %d1
# DIS: bfffo %d0{0:2}, %d1
# DIS: bfffo $0:l{0:6}, %d0
# DIS: bfffo $12345678:l{0:6}, %d0

# The disassembler's canonical spelling reassembles to the same encodings.
# ROUNDTRIP: bfclr (%a1){%d1:1}
# ROUNDTRIP-SAME: encoding: [0xec,0xd1,0x08,0x41]
# ROUNDTRIP: bfset (%a3){%d4:2}
# ROUNDTRIP-SAME: encoding: [0xee,0xd3,0x09,0x02]
# ROUNDTRIP: bfffo %d0{18:12}, %d1
# ROUNDTRIP-SAME: encoding: [0xed,0xc0,0x14,0x8c]
# ROUNDTRIP: bfffo %d0{17:2}, %d2
# ROUNDTRIP-SAME: encoding: [0xed,0xc0,0x24,0x42]
# ROUNDTRIP: bfffo %d0{17:1}, %d1
# ROUNDTRIP-SAME: encoding: [0xed,0xc0,0x14,0x41]
# ROUNDTRIP: bfffo %d0{2:12}, %d1
# ROUNDTRIP-SAME: encoding: [0xed,0xc0,0x10,0x8c]
# ROUNDTRIP: bfffo %d0{0:2}, %d1
# ROUNDTRIP-SAME: encoding: [0xed,0xc0,0x10,0x02]
# ROUNDTRIP: bfffo $0:l{0:6}, %d0
# ROUNDTRIP-SAME: encoding: [0xed,0xf9,0x00,0x06,0x00,0x00,0x00,0x00]
# ROUNDTRIP: bfffo $12345678:l{0:6}, %d0
# ROUNDTRIP-SAME: encoding: [0xed,0xf9,0x00,0x06,0x12,0x34,0x56,0x78]

# RELOC: R_68K_32 external_absolute 0x4

# Mach-O places the relocation at the 32-bit address extension after the
# selector word and stores the symbol addend in that extension.
# MACHO: 0010: EDC01441 EDC0108C EDC01002 EDF90006
# MACHO: 0020: 00000004 EDF90006 12345678
# MACHO: Relocations [
# MACHO: Offset: 0x20
# MACHO: Length: 2
# MACHO: Type: GENERIC_RELOC_VANILLA (0)
# MACHO: Symbol: external_absolute

# CPU-COUNT-9: error: instruction requires a CPU feature not currently enabled
# PRE20: <unknown>
