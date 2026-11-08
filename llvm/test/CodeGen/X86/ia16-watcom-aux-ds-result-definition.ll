; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: IA16 auxiliary DS result definitions are not implemented
define x86_watcallcc ptr addrspace(3) @definition() #0 {
  ret ptr addrspace(3) null
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" }
