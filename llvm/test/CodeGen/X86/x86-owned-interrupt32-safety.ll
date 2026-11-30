; RUN: not llc -mtriple=i386-unknown-linux-elf -relocation-model=static -verify-machineinstrs -o /dev/null %s 2>&1 | FileCheck %s

; CHECK: invalid x86-owned-interrupt32 function 'stack_protected': does not support stack-protector instrumentation
; CHECK: invalid x86-owned-interrupt32 function 'may_unwind': does not support exceptions or unwind tables
define void @stack_protected(ptr %state) nounwind ssp #0 {
entry:
  ret void
}

define void @may_unwind(ptr %state) #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-interrupt32-stack-top"="gate_stack_top"
  "x86-owned-interrupt32-data-selector"="32"
  "x86-owned-interrupt32-stack-selector"="48"
}
