; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: invalid IA16 auxiliary DS result contract
declare x86_watcallcc i32 @external()
define i32 @invalid_call() {
  %r = call x86_watcallcc i32 @external() #0
  ret i32 %r
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" }
