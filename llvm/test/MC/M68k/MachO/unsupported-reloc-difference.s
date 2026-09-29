; RUN: not llvm-mc -triple=m68k-unknown-macho -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

.data
Lleft:
  .long 0

.text
Lright:
  .long 0
  .long Lleft - Lright

; CHECK: error: unsupported M68k Mach-O symbol difference relocation
