# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: ld64.lld -arch m68k -static -e _main -o %t.default %t.o
# RUN: llvm-nm -n %t.default | FileCheck %s --check-prefix=DEFAULT
# RUN: ld64.lld -arch m68k -static -pagezero_size 0x4000 -e _main -o %t.custom %t.o
# RUN: llvm-nm -n %t.custom | FileCheck %s --check-prefix=CUSTOM

# DEFAULT: 00002000 A __mh_execute_header
# CUSTOM: 00004000 A __mh_execute_header

.section __TEXT,__text
.globl _main
_main:
  rts
