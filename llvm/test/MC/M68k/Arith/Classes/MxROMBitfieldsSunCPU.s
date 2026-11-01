# RUN: not llvm-mc -triple=m68k -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=M68000
# RUN: llvm-mc -triple=m68k -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=M68020

# Sun dynamic bit-field memory operands use the existing 68020 instructions.
# M68000-COUNT-2: instruction requires a CPU feature not currently enabled
# M68020: encoding: [0xef,0xd0,0x08,0x62]
# M68020: encoding: [0xe9,0xd0,0x08,0x21]
bfins d0,a0@{d1:d2}
bfextu a0@{d0:d1},d0
