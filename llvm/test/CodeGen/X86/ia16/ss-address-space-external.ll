; RUN: llc -mtriple=x86_64-unknown-linux-gnu -O2 -verify-machineinstrs < %s | FileCheck %s

; IA16's late SS-prefix optimization must not alter ordinary x86 codegen.
target triple = "x86_64-unknown-linux-gnu"

define i64 @external_x86_ss(ptr addrspace(258) %p) {
; CHECK-LABEL: external_x86_ss:
; CHECK: movq %ss:(%rdi), %rax
  %v = load volatile i64, ptr addrspace(258) %p
  ret i64 %v
}
