; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o - | llvm-objdump -d --no-show-raw-insn --mcpu=M68020 - \
; RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68020 -show-encoding \
; RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

; Motorola M68000 Family PRM pp. 6-22–6-23 assigns MSP control number 0x803
; on M68020 and later. Its extension word keeps the general D/A register in
; bits 15:12. MSP is distinct from MOVEC USP (0x800) and implicit MOVE USP.
; The spellings below cover the MOVC alias, optional register prefixes, and
; case-insensitive register parsing. Disassembly canonicalizes the alias.
; ENC: movec %msp, %d1
; ENC-SAME: encoding: [0x4e,0x7a,0x18,0x03]
MoVc MSP,D1
; ENC: movec %d1, %msp
; ENC-SAME: encoding: [0x4e,0x7b,0x18,0x03]
movec %d1,%mSp
; ENC: movec %msp, %a4
; ENC-SAME: encoding: [0x4e,0x7a,0xc8,0x03]
movec %msp,%a4
; ENC: movec %a4, %msp
; ENC-SAME: encoding: [0x4e,0x7b,0xc8,0x03]
movec %a4,%msp

; DIS: movec %msp, %d1
; DIS: movec %d1, %msp
; DIS: movec %msp, %a4
; DIS: movec %a4, %msp

; ROUNDTRIP: movec %msp, %d1
; ROUNDTRIP-SAME: encoding: [0x4e,0x7a,0x18,0x03]
; ROUNDTRIP: movec %d1, %msp
; ROUNDTRIP-SAME: encoding: [0x4e,0x7b,0x18,0x03]
; ROUNDTRIP: movec %msp, %a4
; ROUNDTRIP-SAME: encoding: [0x4e,0x7a,0xc8,0x03]
; ROUNDTRIP: movec %a4, %msp
; ROUNDTRIP-SAME: encoding: [0x4e,0x7b,0xc8,0x03]
