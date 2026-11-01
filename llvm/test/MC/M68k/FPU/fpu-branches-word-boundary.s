# RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o

# Signed word branch displacement endpoints, adjusted for the opcode + 2 PC
# base, are accepted.
# The negative endpoint is -32768; the positive aligned endpoint is +32766.
.Lzero:
.space 32766
fbge.w .Lzero
fbge.w .Lpositive
.space 32764
.Lpositive:
