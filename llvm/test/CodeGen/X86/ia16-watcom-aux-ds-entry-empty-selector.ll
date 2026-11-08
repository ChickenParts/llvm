; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: IA16 selected data segment requires a linker symbol
define x86_watcallcc void @entry(ptr addrspace(3) %p) #0 {
  ret void
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "ia16-loadds" "ia16-loadds-segment"="" }
