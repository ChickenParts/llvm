; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t.68000
; RUN: llvm-objdump -d --mcpu=M68000 %t.68000 | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.68040
; RUN: llvm-objdump -d --mcpu=M68040 %t.68040 | FileCheck %s --check-prefix=DIS

; Word-indexed PC-relative JMP uses the 68000 brief extension at both CPU
; levels when the displacement fits signed eight bits.
; ENC: jmp (-128,%pc,%d1.W)
; ENC-SAME: encoding: [0x4e,0xfb,0x10,0x80]
jmp (-128,%pc,%d1.w)
; ENC: jmp (-1,%pc,%d1.W)
; ENC-SAME: encoding: [0x4e,0xfb,0x10,0xff]
jmp (-1,%pc,%d1.w)
; ENC: jmp (0,%pc,%d1.W)
; ENC-SAME: encoding: [0x4e,0xfb,0x10,0x00]
jmp (0,%pc,%d1.w)
; ENC: jmp (127,%pc,%d1.W)
; ENC-SAME: encoding: [0x4e,0xfb,0x10,0x7f]
jmp (127,%pc,%d1.w)

; DIS: jmp (-128,%pc,%d1.W)
; DIS: jmp (-1,%pc,%d1.W)
; DIS: jmp (0,%pc,%d1.W)
; DIS: jmp (127,%pc,%d1.W)
