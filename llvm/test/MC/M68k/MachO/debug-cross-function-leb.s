; RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t
; RUN: llvm-objdump -s %t | FileCheck %s --check-prefix=DATA
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=RELOC
; RUN: not llvm-mc -triple=m68k-next-nextstep -defsym=SUBSECTIONS=1 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERROR

; Debug location lists can use a section-relative base spanning functions.
; Alignment puts the labels in different fragments and globals define atoms,
; but without subsections-via-symbols the linker preserves their difference.
.section __TEXT,__text,regular,pure_instructions
.globl _first
_first:
Lbegin:
.byte 0,0
.p2align 2,0
.globl _second
_second:
Lend:
.byte 0,0
.section __DWARF,__debug_loclists,regular,debug
.uleb128 Lend-Lbegin
.sleb128 Lbegin-Lend
.section __DATA,__data
.long Lend-Lbegin

.ifdef SUBSECTIONS
.subsections_via_symbols
.endif

; DATA: Contents of section __DWARF,__debug_loclists:
; DATA-NEXT: 0006 047c
; DATA: Contents of section __DATA,__data:
; DATA-NEXT: 0008 00000004
; RELOC: Relocations [
; RELOC-NEXT: ]
; ERROR: error: unsupported M68k Mach-O symbol difference relocation
