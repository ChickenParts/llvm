; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=DIS
; RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68020 %t \
; RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68020 -show-encoding \
; RUN:   | FileCheck %s --check-prefix=ROUNDTRIP
; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 \
; RUN:   | FileCheck %s --check-prefix=PREFIX

; These are the unchanged original FPSP and locore spellings. Immediate
; markers on static selectors are accepted for source compatibility.
; Sun An@ syntax is detected automatically; only the three direct Dn forms
; below require -m68k-register-prefix-optional when written without a prefix.
; ENC: bfextu %d2{0:3}, %d1
; ENC-SAME: encoding: [0xe9,0xc2,0x10,0x03]
bfextu d2{#0:#3},d1
; ENC: bfextu %d3{0:3}, %d6
; ENC-SAME: encoding: [0xe9,0xc3,0x60,0x03]
bfextu d3{#0:#3},d6
; ENC: bfextu 74(%sp){0:4}, %d0
; ENC-SAME: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
bfextu sp@(74){#0:#4},d0
; ENC: bfextu 74(%sp){0:4}, %d0
; ENC-SAME: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
bfextu sp @(74){#0:#4},d0
; ENC: bfextu 74(%sp){0:4}, %d0
; ENC-SAME: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
bfextu %sp@(74){#0:#4},%d0
; ENC: bfextu 74(%sp){0:4}, %d0
; ENC-SAME: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
bfextu %sp @(74){#0:#4},%d0
; ENC: bfextu %d7{31:32}, %d7
; ENC-SAME: encoding: [0xe9,0xc7,0x77,0xc0]
bfextu d7{#31:#32},d7
; ENC: bfextu -32768(%sp){31:32}, %d7
; ENC-SAME: encoding: [0xe9,0xef,0x77,0xc0,0x80,0x00]
bfextu sp@(-32768){#31:#32},d7
; ENC: bfextu -128(%a6){26:2}, %d1
; ENC-SAME: encoding: [0xe9,0xee,0x16,0x82,0xff,0x80]
bfextu a6@(-192 +64){#26:#2},d1
; ENC: bfextu 74(%sp){0:4}, %d0
; ENC-SAME: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
bfextu sp@(74 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0 +0){#0:#4},d0
rts

; DIS: bfextu %d2{0:3}, %d1
; DIS: bfextu %d3{0:3}, %d6
; DIS: bfextu 74(%sp){0:4}, %d0
; DIS: bfextu 74(%sp){0:4}, %d0
; DIS: bfextu 74(%sp){0:4}, %d0
; DIS: bfextu 74(%sp){0:4}, %d0
; DIS: bfextu %d7{31:32}, %d7
; DIS: bfextu -32768(%sp){31:32}, %d7
; DIS: bfextu -128(%a6){26:2}, %d1
; DIS: bfextu 74(%sp){0:4}, %d0
; DIS: rts
; ROUNDTRIP: bfextu %d2{0:3}, %d1
; ROUNDTRIP-SAME: encoding: [0xe9,0xc2,0x10,0x03]
; ROUNDTRIP: encoding: [0xe9,0xc3,0x60,0x03]
; ROUNDTRIP: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
; ROUNDTRIP: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
; ROUNDTRIP: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
; ROUNDTRIP: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
; ROUNDTRIP: encoding: [0xe9,0xc7,0x77,0xc0]
; ROUNDTRIP: encoding: [0xe9,0xef,0x77,0xc0,0x80,0x00]
; ROUNDTRIP: encoding: [0xe9,0xee,0x16,0x82,0xff,0x80]
; ROUNDTRIP: encoding: [0xe9,0xef,0x00,0x04,0x00,0x4a]
; CPU-COUNT-10: error: instruction requires a CPU feature not currently enabled
; PREFIX-COUNT-3: error:
