# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s \
# RUN:   -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-objdump --mcpu=M68000 -d %t.elf \
# RUN:   | FileCheck %s --check-prefix=DIS

# Memory ROXR rotates a single word by one bit on M68000-family CPUs. The
# opcode and operation are from the M68000 Family PRM, p. 4-163, and the GNU
# m68k opcode table's roxrw entry. X is both read and updated by the operation.

# ENC: roxr.w (4,%a0)
# ENC-SAME: encoding: [0xe4,0xe8,0x00,0x04]
roxrw a0@(4)

# The signed 16-bit displacement endpoints use different address registers.
# ENC: roxr.w (-32768,%a5)
# ENC-SAME: encoding: [0xe4,0xed,0x80,0x00]
roxrw a5@(-32768)
# ENC: roxr.w (32767,%sp)
# ENC-SAME: encoding: [0xe4,0xef,0x7f,0xff]
roxrw a7@(32767)

# A symbolic displacement keeps its 16-bit data relocation.
# ENC: roxr.w (_roxr_displacement,%a1)
# ENC-SAME: encoding: [0xe4,0xe9,A,A]
# ENC-NEXT: fixup A - offset: 2, value: _roxr_displacement, kind: FK_Data_2
roxrw a1@(_roxr_displacement:w)

# ELF: 0xE R_68K_16 _roxr_displacement 0x0

# DIS: roxr.w (4,%a0)
# DIS: roxr.w (-32768,%a5)
# DIS: roxr.w (32767,%sp)
# DIS: roxr.w (0,%a1)
