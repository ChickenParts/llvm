; RUN: llc -mtriple=m68k-next-unknown-macho -O0 -filetype=asm < %s | FileCheck %s

define i32 @next_entry(i32 %value) {
entry:
  ret i32 %value
}

; CHECK: _next_entry:
