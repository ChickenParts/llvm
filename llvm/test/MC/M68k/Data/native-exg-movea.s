# RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68000 %t.o | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68000 %t.o \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k -mcpu=M68000 -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

# EXG exchanges two data registers, two address registers, or one of each.
# These forms are part of the 68000 integer instruction set and do not alter
# the condition codes.
# ENC: exg %d0, %d1
# ENC-SAME: encoding: [0xc1,0x41]
exg d0,d1
# ENC: exg %a0, %a1
# ENC-SAME: encoding: [0xc1,0x49]
exg a0,a1
# ENC: exg %d1, %a2
# ENC-SAME: encoding: [0xc3,0x8a]
exg d1,a2

# MOVEA.W sign-extends its source word; MOVEA.L copies the full longword.
# Sun/GNU legacy syntax selects the same EA fields as the canonical MOVE.
# ENC: movea.w #0, %a1
# ENC-SAME: encoding: [0x32,0x7c,0x00,0x00]
moveaw #0,a1
# ENC: movea.l #0, %a1
# ENC-SAME: encoding: [0x22,0x7c,0x00,0x00,0x00,0x00]
moveal #0,a1
# ENC: movea.l (10,%a6), %a0
# ENC-SAME: encoding: [0x20,0x6e,0x00,0x0a]
moveal a6@(6 +4),a0
# ENC: movea.l (%sp)+, %a0
# ENC-SAME: encoding: [0x20,0x5f]
moveal a7@+,a0

# The existing decoder keeps its canonical MOVE spelling for address-register
# destinations, while EXG decodes to its native mnemonic.
# DIS: exg %d0, %d1
# DIS: exg %a0, %a1
# DIS: exg %d1, %a2
# DIS: move.w {{.*}}%a1
# DIS: move.l {{.*}}%a1
# DIS: move.l {{.*}}%a0

# ROUNDTRIP: exg %d0, %d1
# ROUNDTRIP-SAME: encoding: [0xc1,0x41]
# ROUNDTRIP: exg %a0, %a1
# ROUNDTRIP-SAME: encoding: [0xc1,0x49]
# ROUNDTRIP: exg %d1, %a2
# ROUNDTRIP-SAME: encoding: [0xc3,0x8a]
# ROUNDTRIP: move.w #0, %a1
# ROUNDTRIP-SAME: encoding: [0x32,0x7c,0x00,0x00]
# ROUNDTRIP: move.l #0, %a1
# ROUNDTRIP-SAME: encoding: [0x22,0x7c,0x00,0x00,0x00,0x00]
# ROUNDTRIP: move.l (10,%a6), %a0
# ROUNDTRIP-SAME: encoding: [0x20,0x6e,0x00,0x0a]
# ROUNDTRIP: move.l (%sp)+, %a0
# ROUNDTRIP-SAME: encoding: [0x20,0x5f]
