; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS
; RUN: echo '0x48 0xe7 0x38 0x00 0x48 0xe7 0x38 0x70 0x48 0xd0 0x0e 0x1c 0x4c 0xd8 0x0e 0x1c' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68000 -disassemble -show-encoding \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68000 -show-encoding \
; RUN:   | FileCheck %s --check-prefix=RT

; ENC:      movem.l %d2-%d4, -(%sp)
; ENC-SAME: encoding: [0x48,0xe7,0x38,0x00]
; DIS: movem.l %d2-%d4, -(%sp)
movem.l %d2-%d4, -(%sp)

; ENC:      movem.l %d2-%d4/%a1-%a3, -(%sp)
; ENC-SAME: encoding: [0x48,0xe7,0x38,0x70]
; DIS: movem.l %d2-%d4/%a1-%a3, -(%sp)
movem.l %d2-%d4/%a1-%a3, -(%sp)

; ENC:      movem.l %d2-%d4/%a1-%a3, (%a0)
; ENC-SAME: encoding: [0x48,0xd0,0x0e,0x1c]
; DIS: movem.l %d2-%d4/%a1-%a3, (%a0)
movem.l %d2-%d4/%a1-%a3, (%a0)

; ENC:      movem.l (%a0)+, %d2-%d4/%a1-%a3
; ENC-SAME: encoding: [0x4c,0xd8,0x0e,0x1c]
; DIS: movem.l (%a0)+, %d2-%d4/%a1-%a3
movem.l (%a0)+, %d2-%d4/%a1-%a3

; RT:      movem.l %d2-%d4, -(%sp)
; RT-SAME: encoding: [0x48,0xe7,0x38,0x00]
; RT:      movem.l %d2-%d4/%a1-%a3, -(%sp)
; RT-SAME: encoding: [0x48,0xe7,0x38,0x70]
; RT:      movem.l %d2-%d4/%a1-%a3, (%a0)
; RT-SAME: encoding: [0x48,0xd0,0x0e,0x1c]
; RT:      movem.l (%a0)+, %d2-%d4/%a1-%a3
; RT-SAME: encoding: [0x4c,0xd8,0x0e,0x1c]
