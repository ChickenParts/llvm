# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s

.text

# A dynamic offset extension reserves bits 10:9. Setting bit 10 must not
# decode as a valid BFEXTU selector.
.short 0xe9c4, 0x0cc4

# CHECK: <unknown>
