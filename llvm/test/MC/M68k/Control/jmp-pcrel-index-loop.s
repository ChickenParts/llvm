; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s --check-prefix=BYTES

; This is the compact unrolled copy loop shape from the original libc. Its
; brief JMP is four bytes; each MOVE.L is one word, so offsets 2 through 18
; still address the same eight instructions and the end of the block.
; ENC: jmp (0,%pc,%d1)
; ENC-SAME: encoding: [0x4e,0xfb,0x18,0x00]
jmp (0,%pc,%d1)
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+
move.l (%a0)+,(%a1)+

; BYTES: 0000: 4EFB1800 22D822D8 22D822D8 22D822D8 |N...".".".".".".|
; BYTES: 0010: 22D822D8 |".".| 
