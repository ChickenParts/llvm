; RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-readobj --file-headers --sections --section-data --symbols --relocations \
; RUN:   --expand-relocs %t.o | FileCheck %s

; CHECK: Format: Mach-O 32-bit m68k
; CHECK: Arch: m68k
; CHECK: CpuType: MC680x0 (0x6)
; CHECK: CpuSubType: CPU_SUBTYPE_MC68040 (0x2)
; CHECK: Name: __text
; CHECK: Name: __data
; CHECK: SectionData (
; CHECK: 0000: 00000004 00000000
; CHECK: Relocations [
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: Type: GENERIC_RELOC_VANILLA (0)
; CHECK-DAG: PCRel: 0
; CHECK-DAG: PCRel: 0
; CHECK-DAG: PCRel: 1
; CHECK-DAG: PCRel: 1
; CHECK-DAG: PCRel: 1
; CHECK-DAG: PCRel: 1
; CHECK-DAG: Length: 2
; CHECK-DAG: Length: 2
; CHECK-DAG: Length: 2
; CHECK-DAG: Length: 2
; CHECK-DAG: Length: 2
; CHECK-DAG: Length: 2
; CHECK-DAG: Symbol: _external
; CHECK-DAG: Symbol: _external
; CHECK-DAG: Symbol: _external
; CHECK-DAG: Section: __data
; CHECK-DAG: Section: __data
; CHECK-DAG: Section: __data

; CHECK: Name: _entry
; CHECK: Name: _external

.text
.globl _entry
_entry:
  moveq #42, %d0
  bsr.w _external
  bsr.w Ldata
  lea (_external,%pc), %a0
  lea (Ldata,%pc), %a0
  rts
  .long Ldata + 4

.data
.globl _data
_data:
  .long _external + 4
Ldata:
  .long 0
