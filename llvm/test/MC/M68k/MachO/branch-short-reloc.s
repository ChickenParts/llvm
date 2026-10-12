; RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --expand-relocs %t | FileCheck %s

beq.s _external_short

; CHECK: Relocations [
; CHECK: Address: 0x1
; CHECK: PCRel: 1
; CHECK: Length: 0
; CHECK: Type: GENERIC_RELOC_VANILLA (0)
; CHECK: Symbol: _external_short
