# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=M68020
# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M68000

# An index-suppressed full-format displacement is 68020+, including for
# register-to-memory and ADDA source forms.
# M68020: adda.w (100000,%a0), %a0
# M68020-SAME: encoding: [0xd0,0xf0,0x01,0x70,0x00,0x01,0x86,0xa0]
adda.w 100000(%a0), %a0
# M68020: eor.l %d0, (100000,%a0)
# M68020-SAME: encoding: [0xb1,0xb0,0x01,0x70,0x00,0x01,0x86,0xa0]
eor.l %d0, 100000(%a0)

# M68000: error:
# M68000: error:
