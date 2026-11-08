; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: invalid IA16 auxiliary DS parameter contract
declare x86_watcallcc void @external(i16)
define void @invalid_call() {
  call x86_watcallcc void @external(i16 1) #0
  ret void
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="ds" }
