; RUN: llc -mtriple=i386-unknown-linux-elf -verify-machineinstrs -o - %s | FileCheck %s

; The default gate merges only arithmetic flags and leaves RF as captured.
; CHECK-LABEL: default_gate:
; CHECK: andl $2261, %eax
; CHECK: andl $-2262, %edx
; CHECK-NEXT: orl %eax, %edx
; CHECK-NEXT: movl %edx, %fs:60(%ebx)
; CHECK-NOT: andl $67797, %eax

; Opt-in may set RF from the staged state, but the original bit remains in
; the frame when the staged bit is clear because only an OR is emitted.
; CHECK-LABEL: resume_gate:
; CHECK: andl $67797, %eax
; CHECK: andl $-2262, %edx
; CHECK-NEXT: orl %eax, %edx
; CHECK-NEXT: movl %edx, %fs:60(%ebx)

define void @default_gate(ptr %state) nounwind #0 {
entry:
  ret void
}

define void @resume_gate(ptr %state) nounwind #1 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-interrupt32-stack-top"="gate_stack_top"
  "x86-owned-interrupt32-data-selector"="32"
  "x86-owned-interrupt32-stack-selector"="48"
}

attributes #1 = {
  "x86-owned-interrupt32-stack-top"="gate_stack_top"
  "x86-owned-interrupt32-data-selector"="32"
  "x86-owned-interrupt32-stack-selector"="48"
  "x86-owned-interrupt32-resume-flag"
}
