; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s --check-prefix=M68000
; RUN: llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s --check-prefix=M68010
; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=M68020
; RUN: not llvm-mc -triple=m68k -mcpu=M68060 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=M68060

; On M68000/M68010, $ff is an ordinary -1 byte displacement. On M68020 and
; later, it selects the long-displacement extension and cannot be forced short.
; M68000: 0000: 67FF
; M68010: 0000: 67FF
beq.s -1

; M68020: error:
; M68020-SAME: short branch displacement uses the long extension sentinel
; M68060: error:
; M68060-SAME: short branch displacement uses the long extension sentinel
