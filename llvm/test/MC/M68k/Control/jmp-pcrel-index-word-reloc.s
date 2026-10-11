; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU-ERR

; An unresolved word-index displacement keeps the full-format PC32 fixup.
; ENC: jmp (external_word_indexed,%pc,%d1.W)
; ENC-SAME: encoding: [0x4e,0xfb,0x11,0x30,A,A,A,A]
jmp (external_word_indexed,%pc,%d1.w)

; CHECK: Relocations [
; CHECK:   0x4 R_68K_PC32 external_word_indexed 0x2

; A symbolic word-index displacement cannot use a full-format relocation on
; M68000, which has no full-format indexed addressing mode.
; CPU-ERR: error: invalid operand for instruction
