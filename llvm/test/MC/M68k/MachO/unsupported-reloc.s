; RUN: not llvm-mc -triple=m68k-unknown-macho -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

.data
  .long _external@GOTOFF

; CHECK: error: unsupported M68k Mach-O relocation modifier
