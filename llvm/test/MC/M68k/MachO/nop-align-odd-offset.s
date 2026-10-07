; RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR

; The required one-byte padding cannot be formed from two-byte NOPs while
; preserving this two-byte alignment. The assembler must diagnose it instead
; of trying to add the alignment forever.
; ERR: error: cannot emit 1 byte of NOP padding

.section __TEXT,__text,regular,pure_instructions
.byte 0
.p2align 1
.byte 0
