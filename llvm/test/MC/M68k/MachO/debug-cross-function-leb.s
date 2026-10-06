; RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t
; RUN: llvm-objdump -s %t | FileCheck %s --check-prefix=DATA
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=RELOC
; RUN: llvm-mc -triple=m68k-next-nextstep -defsym=SUBSECTIONS=1 -filetype=obj %s -o %t.subsections
; RUN: llvm-objdump -s %t.subsections | FileCheck %s --check-prefix=DATA
; RUN: not llvm-mc -triple=m68k-next-nextstep -defsym=CROSS_SECTION=1 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERROR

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
.ifdef CROSS_SECTION
.section __TEXT,__other,regular,pure_instructions
.endif
Lend:
.byte 0,0
.section __DWARF,__debug_loclists,regular,debug
.uleb128 Lend-Lbegin
.sleb128 Lbegin-Lend

.ifdef SUBSECTIONS
.subsections_via_symbols
.endif

; DATA: Contents of section __DWARF,__debug_loclists:
; DATA-NEXT: 0006 047c
; RELOC: Relocations [
; RELOC-NEXT: ]
; ERROR: error: .uleb128 expression is not absolute
