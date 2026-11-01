# RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: llvm-readobj --sections --section-data %t.o \
# RUN:   | FileCheck %s --check-prefix=BYTES
# RUN: llvm-objdump -d --mcpu=M68040 %t.o \
# RUN:   | FileCheck %s --check-prefix=DIS

# FBcc word and long displacements both use the address at opcode + 2.
# The object bytes check forward and backward local targets at both widths.
#
# BYTES: 0000: F2930004 4E71F28E FFFEF2D3 00000006
# BYTES: 0010: 4E714E71 F2CEFFFF FFFC
#
# DIS: fbge.w
# DIS: fbne.w
# DIS: fbge.l
# DIS: fbne.l

.text
fbge.w .Lforward_word
nop
.Lforward_word:
fbne.w .Lforward_word
fbge.l .Lforward_long
nop
.Lforward_long:
nop
fbne.l .Lforward_long
