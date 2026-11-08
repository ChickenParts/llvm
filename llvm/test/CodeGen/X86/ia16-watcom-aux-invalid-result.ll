; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: invalid IA16 aux result register contract

declare x86_watcallcc i16 @external()
define i16 @invalid_call() {
  %r = call x86_watcallcc i16 @external() #0
  ret i16 %r
}
attributes #0 = { "watcom_value_regs"="" }
