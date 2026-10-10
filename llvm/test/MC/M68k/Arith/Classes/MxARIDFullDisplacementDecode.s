; RUN: echo '0x00 0xb5 0x00 0x00 0x00 0x80 0x01 0x70' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=TRUNC
; RUN: echo '0x00 0xb5 0x00 0x00 0x00 0x80 0x01 0x70 0x00 0x00 0x80 0x00 0x4e 0x71' | llvm-mc -triple=m68k -mcpu=M68000 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=BASE
; RUN: echo '0x4e 0x71 0x00' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=ODD

; The full-format marker is present, but its required long base displacement
; is truncated. Do not reinterpret it as an ordinary indexed instruction.
; TRUNC: warning: invalid instruction encoding

; On a 68000 the same extension remains the brief form, followed by ordinary
; instructions; only 68020-and-later disassemblers consume a full displacement.
; BASE: or.l #128, (112,%a5,%d1.W)
; BASE-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x10,0x70]
; BASE: nop

; A short odd trailing input after a valid instruction is rejected cleanly.
; ODD: warning: invalid instruction encoding
; ODD: nop
