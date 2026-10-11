; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=FULL
; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; The signed-byte boundary selects the brief form, but 128 needs the full
; 68020-format displacement and is unavailable on M68000.
; FULL: jmp (128,%pc,%d1.W)
; FULL-SAME: encoding: [0x4e,0xfb,0x11,0x30,0x00,0x00,0x00,0x80]
; ERR: error: invalid operand for instruction
jmp (128,%pc,%d1.w)
