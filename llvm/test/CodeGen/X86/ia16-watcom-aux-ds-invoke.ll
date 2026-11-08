; RUN: ulimit -c 0 && not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: LLVM ERROR: IA16 auxiliary DS calls cannot unwind
declare i32 @__gxx_personality_v0(...)
declare x86_watcallcc void @external()
define void @invoke_ds() personality ptr addrspace(1) @__gxx_personality_v0 {
  invoke x86_watcallcc void @external() #0 to label %done unwind label %exception
done:
  ret void
exception:
  %lp = landingpad { ptr, i32 } cleanup
  resume { ptr, i32 } %lp
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ds" }
