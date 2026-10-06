; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC

; An unresolved DBcc target needs a signed 16-bit PC-relative relocation at
; the displacement word, with the DBcc architectural PC base at opcode + 2.
; ENC: dbne %d2, external_dbcc
; ENC-SAME: encoding: [0x56,0xca,A,A]
dbne %d2, external_dbcc

; CHECK: Relocations [
; CHECK:   0x2 R_68K_PC16 external_dbcc 0x0
