# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68020 %t \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:       -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CPU

.text

# These unchanged FPSP forms exercise static indirect and displaced memory,
# static data-register fields, and a dynamic offset with a static width.
# ENC: bfclr 2(%a0){0:8}
# ENC-SAME: encoding: [0xec,0xe8,0x00,0x08,0x00,0x02]
bfclr a0@(2){#0:#8}

# ENC: bfextu %d4{%d3:4}, %d0
# ENC-SAME: encoding: [0xe9,0xc4,0x08,0xc4]
bfextu d4{d3:#4},d0

# ENC: bfextu (%a0){28:4}, %d0
# ENC-SAME: encoding: [0xe9,0xd0,0x07,0x04]
bfextu a0@{#28:#4},d0

# ENC: bfexts -204(%a6){1:15}, %d0
# ENC-SAME: encoding: [0xeb,0xee,0x00,0x4f,0xff,0x34]
bfexts a6@(-192 -12){#1:#15},d0

# ENC: bfins %d0, -116(%a6){4:12}
# ENC-SAME: encoding: [0xef,0xee,0x01,0x0c,0xff,0x8c]
bfins d0,a6@(-192 +76){#4:#12}

# ENC: bfins %d0, %d3{26:2}
# ENC-SAME: encoding: [0xef,0xc3,0x06,0x82]
bfins d0,d3{#26:#2}

# ENC: bfexts %d0{25:7}, %d0
# ENC-SAME: encoding: [0xeb,0xc0,0x06,0x47]
bfexts d0{#25:#7},d0

# ENC: bfffo 4(%a0){0:32}, %d7
# ENC-SAME: encoding: [0xed,0xe8,0x70,0x00,0x00,0x04]
bfffo a0@(4){#0:#32},d7

# A symbolic d16 displacement must stay in the address-register EA path and
# retain its relocation and addend instead of being consumed as an absolute
# bit-field address expression.
# ENC: bfffo bf_disp_symbol+4(%a0){0:32}, %d7
# ENC-SAME: encoding: [0xed,0xe8,0x70,0x00,A,A]
# ENC-NEXT: fixup A - offset: 4, value: bf_disp_symbol+4, kind: FK_Data_2
bfffo bf_disp_symbol+4(%a0){#0:#32},d7
rts

# DIS: bfclr 2(%a0){0:8}
# DIS: bfextu %d4{%d3:4}, %d0
# DIS: bfextu (%a0){28:4}, %d0
# DIS: bfexts -204(%a6){1:15}, %d0
# DIS: bfins %d0, -116(%a6){4:12}
# DIS: bfins %d0, %d3{26:2}
# DIS: bfexts %d0{25:7}, %d0
# DIS: bfffo 4(%a0){0:32}, %d7
# DIS: rts

# ROUNDTRIP: bfclr 2(%a0){0:8}
# ROUNDTRIP-SAME: encoding: [0xec,0xe8,0x00,0x08,0x00,0x02]
# ROUNDTRIP: bfextu %d4{%d3:4}, %d0
# ROUNDTRIP-SAME: encoding: [0xe9,0xc4,0x08,0xc4]
# ROUNDTRIP: bfextu (%a0){28:4}, %d0
# ROUNDTRIP-SAME: encoding: [0xe9,0xd0,0x07,0x04]
# ROUNDTRIP: bfexts -204(%a6){1:15}, %d0
# ROUNDTRIP-SAME: encoding: [0xeb,0xee,0x00,0x4f,0xff,0x34]
# ROUNDTRIP: bfins %d0, -116(%a6){4:12}
# ROUNDTRIP-SAME: encoding: [0xef,0xee,0x01,0x0c,0xff,0x8c]
# ROUNDTRIP: bfins %d0, %d3{26:2}
# ROUNDTRIP-SAME: encoding: [0xef,0xc3,0x06,0x82]
# ROUNDTRIP: bfexts %d0{25:7}, %d0
# ROUNDTRIP-SAME: encoding: [0xeb,0xc0,0x06,0x47]
# ROUNDTRIP: bfffo 4(%a0){0:32}, %d7
# ROUNDTRIP-SAME: encoding: [0xed,0xe8,0x70,0x00,0x00,0x04]

# CPU-COUNT-9: error: instruction requires a CPU feature not currently enabled
