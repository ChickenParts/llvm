; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s --check-prefix=RELOC

; JMP to a symbolic target uses an absolute long address and an R_68K_32
; relocation. This is the original NeXT assembler spelling used by sigtramp.
; ENC: jmp external_abort
; ENC-SAME: encoding: [0x4e,0xf9,A,A,A,A]
jmp external_abort

; RELOC: Relocations [
; RELOC: 0x2 R_68K_32 external_abort 0x0
