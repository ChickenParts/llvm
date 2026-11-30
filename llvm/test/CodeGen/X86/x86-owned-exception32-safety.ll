; RUN: not llc -mtriple=i386-unknown-linux-elf -relocation-model=static \
; RUN:   -o /dev/null %s 2>&1 | FileCheck %s

; CHECK: invalid x86-owned-exception32 function 'stack_protected': does not support stack-protector instrumentation
define void @stack_protected(ptr %state, i32 %error_code) nounwind ssp #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-exception32-stack-top"="exception_stack_top"
  "x86-owned-exception32-data-selector"="32"
  "x86-owned-exception32-stack-selector"="48"
}
