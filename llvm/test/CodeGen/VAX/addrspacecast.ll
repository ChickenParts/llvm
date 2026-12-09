; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-chickenos -O0 -verify-machineinstrs < %s | FileCheck %s

define ptr @from_user(ptr addrspace(1) %p) {
; CHECK-LABEL: from_user:
; CHECK:       movl 4(%ap), %r0
; CHECK-NEXT:  ret
  %cast = addrspacecast ptr addrspace(1) %p to ptr
  ret ptr %cast
}

define ptr addrspace(1) @to_user(ptr %p) {
; CHECK-LABEL: to_user:
; CHECK:       movl 4(%ap), %r0
; CHECK-NEXT:  ret
  %cast = addrspacecast ptr %p to ptr addrspace(1)
  ret ptr addrspace(1) %cast
}
