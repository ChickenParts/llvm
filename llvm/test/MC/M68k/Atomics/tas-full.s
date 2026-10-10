; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

; Large address-register displacements use the 68020 full indexed format with
; the index suppressed. The following instruction checks the decoded length.
; ENC: tas (33607680,%a5)
; ENC-SAME: encoding: [0x4a,0xf5,0x01,0x70,0x02,0x00,0xd0,0x00]
tas (0x0200d000,%a5)
nop

; DIS: tas (33607680,%a5)
; DIS: 8: 4e 71 nop
