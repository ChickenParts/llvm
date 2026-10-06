; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s --check-prefix=BYTES
; RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS

; Brief PC-relative indexed addressing is legal for JMP on the M68000.
; ENC: jmp (42,%pc,%d0)
; ENC-SAME: encoding: [0x4e,0xfb,0x08,0x2a]
jmp (42,%pc,%d0)

; The brief displacement endpoints are signed eight-bit values.
; ENC: jmp (127,%pc,%d0)
; ENC-SAME: encoding: [0x4e,0xfb,0x08,0x7f]
jmp (127,%pc,%d0)
; ENC: jmp (-128,%pc,%d1)
; ENC-SAME: encoding: [0x4e,0xfb,0x18,0x80]
jmp (-128,%pc,%d1)

; The displacement is based on the address of the extension word.
.Ltarget:
  nop
; ENC: jmp (.Ltarget,%pc,%d1)
; ENC-SAME: encoding: [0x4e,0xfb,0x18,A]
jmp (.Ltarget,%pc,%d1)

; BYTES: 0000: 4EFB082A 4EFB087F 4EFB1880 4E714EFB
; BYTES: 0010: 18FC
; DIS: jmp (42,%pc,%d0)
; DIS: jmp (127,%pc,%d0)
; DIS: jmp (128,%pc,%d1)
; DIS: jmp (252,%pc,%d1)
