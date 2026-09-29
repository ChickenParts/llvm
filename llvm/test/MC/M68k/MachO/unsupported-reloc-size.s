; RUN: not llvm-mc -triple=m68k-unknown-macho -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

.data
  .quad _external

; CHECK: error: unsupported M68k Mach-O fixup kind
