# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68020 -d --start-address=0 --stop-address=6 %t \
# RUN:   | FileCheck %s
# RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=RELOC

# jbsr uses the relaxable branch path. A target outside the word range widens
# to the M68020 long form; an unresolved external call receives a PC32 fixup.
# CHECK: 0: 61 ff 00 00 80 04{{.*}}bsr.l
# RELOC: R_68K_PC32 external_target
jbsr .Lfar
.space 32768
.Lfar:
rts
jbsr external_target
