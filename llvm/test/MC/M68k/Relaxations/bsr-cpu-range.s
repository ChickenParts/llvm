; RUN: split-file %s %t
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %t/external.s -o %t/external.o
; RUN: llvm-objdump --mcpu=M68000 -d %t/external.o | FileCheck %s --check-prefix=WORD
; RUN: llvm-readobj -r %t/external.o | FileCheck %s --check-prefix=RELOC
; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %t/overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR

; WORD: 61 00 00 00{{.*}}bsr.w
; RELOC: R_68K_PC16 external
; ERR: PC-relative displacement out of range

;--- external.s
bsr.b external

;--- overflow.s
bsr.b .Lfar
.space 32768
.Lfar:
  rts
