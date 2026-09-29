; RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-readobj --sections --section-data --relocations --expand-relocs %t.o | FileCheck %s

; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 -filetype=obj %s -o %t.elf
; RUN: llvm-readobj --sections --section-data %t.elf | FileCheck %s --check-prefix=ELF

; ELF: 41FB0970 0000001A 61FF0000 001441FB

; Full-format PC-relative base displacements use the address of the extension
; word as their PC base, two bytes before the displacement field. Branch32
; continues to use the branch displacement field as its PC base.

; CHECK: SectionData (
; CHECK: 0000: 41FB0970 0000001A 61FF0000 001441FB
; CHECK: 0010: 0970FFFF FFF061FF FFFFFFE8 4E714E71
; CHECK: Relocations [
; CHECK-DAG: Offset: 0x12
; CHECK-DAG: Offset: 0x18

.text
_start:
  lea (Ltarget,%pc), %a0
  bsr.l Lbranch
  lea (_external,%pc), %a0
  bsr.l _external
Ltarget:
  nop
Lbranch:
  nop
