| RUN: llvm-mc -triple=m68k-unknown-macho -filetype=obj %s -o %t
| RUN: llvm-objdump -d %t | FileCheck %s
| NeXT/Mach-O retains the original absolute jump encoding.
.text
local:
nop
jmp local
| CHECK: 4e f9
