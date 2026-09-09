## Verify llvm-mc can emit Intel/Microsoft OMF (.obj) object files for the
## IA-16 target via the -omf triple suffix.
##
## Covers: THEADR module name, .text / .data SEGDEFs, .globl → PUBDEF,
## undefined reference → EXTDEF, OFFSET16 and self-relative fixups.

# REQUIRES: x86-registered-target

# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %s -o %t.omf
# RUN: llvm-objdump --private-headers --syms --reloc %t.omf \
# RUN:   | FileCheck %s

# CHECK: file format omf-i86
# CHECK: Module name:
# CHECK: LNAMES
# CHECK-DAG: .text
# CHECK-DAG: .data
# CHECK: SEGDEFs
# CHECK-DAG: .text class=CODE
# CHECK-DAG: .data class=DATA
# CHECK: PUBDEFs
# CHECK: greet
# CHECK: EXTDEFs
# CHECK: printf
# CHECK: SYMBOL TABLE:
# CHECK-DAG: g{{.*}} greet
# CHECK-DAG: *UND* printf
# CHECK: RELOCATION RECORDS
# CHECK-DAG: OFFSET16
# CHECK-DAG: printf

.section .text,"ax",@progbits
.globl greet
greet:
  movw $msg, %ax
  callw printf
  retw
.section .data,"aw",@progbits
msg:
  .asciz "hello"
