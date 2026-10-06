; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC

; Unresolved brief PC-index displacements are 8-bit PC-relative fixups at the
; low byte of the extension word.
; ENC: jmp (external_indexed,%pc,%d0)
; ENC-SAME: encoding: [0x4e,0xfb,0x08,A]
jmp (external_indexed,%pc,%d0)

; CHECK: Relocations [
; CHECK:   0x3 R_68K_PC8 external_indexed 0x1
