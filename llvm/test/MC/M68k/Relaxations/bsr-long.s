; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68020 -d --start-address=0 --stop-address=6 %t | FileCheck %s

; A byte BSR beyond the signed word range must widen twice on M68020+.
; The final instruction is six bytes; the architectural PC base is opcode+2.
; CHECK: 0: 61 ff 00 00 80 04{{.*}}bsr.l{{.*}}$8004
bsr.b .Lfar
.space 32768
.Lfar:
  rts
