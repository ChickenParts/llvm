# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %t/program.s -o %t/program.o
# RUN: ld64.lld -arch m68k -static %t/program.o -o %t/default
# RUN: ruby %S/Inputs/check-nextstep-entry.rb %t/default start
# RUN: ld64.lld -arch m68k -static -e _main %t/program.o -o %t/explicit-main
# RUN: ruby %S/Inputs/check-nextstep-entry.rb %t/explicit-main _main

# NeXTSTEP startup must receive control before _main. An explicit entry keeps
# its normal meaning.

#--- program.s
.section __TEXT,__text
.globl start
start:
  nop
  rts
.globl _main
_main:
  moveq #1, %d0
  rts
