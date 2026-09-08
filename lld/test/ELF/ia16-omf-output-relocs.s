# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-none-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat omf --unresolved-symbols=ignore-all \
# RUN:   %t.o -o %t.obj
# RUN: llvm-objdump --private-headers --reloc %t.obj \
# RUN:   | FileCheck %s

# RUN: not ld.lld -m elf_ia16 --oformat omf --unresolved-symbols=ignore-all \
# RUN:   -Ttext=0 -Tdata=0 %t.o -o %t.overlap.obj 2>&1 | FileCheck %s --check-prefix=OVERLAP
# OVERLAP: section .text virtual address range overlaps with .data

# CHECK: file format omf-i86
# CHECK: EXTDEFs
# CHECK-DAG: extfunc
# CHECK-DAG: extdata
# CHECK: RELOCATION RECORDS FOR [.text]
# CHECK: OFFSET16_REL
# CHECK-SAME: extfunc
# CHECK: RELOCATION RECORDS FOR [.data]
# CHECK-DAG: OFFSET16
# CHECK-DAG: {{^00000002 BASE +extdata$}}
# CHECK-DAG: LOBYTE
# CHECK-DAG: extdata

.text
.globl _start
_start:
  callw extfunc
  retw

.data
.globl refs
refs:
  .word extdata
  .word extdata@SEG16
  .byte extdata
