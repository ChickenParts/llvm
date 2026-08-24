; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null %s 2>&1 \
; RUN:   | FileCheck %s

; CHECK: LLVM ERROR: classic Macintosh Pascal return values are not supported yet

define m68k_rtdcc i16 @unsupported_return(i16 %value) {
entry:
  ret i16 %value
}
