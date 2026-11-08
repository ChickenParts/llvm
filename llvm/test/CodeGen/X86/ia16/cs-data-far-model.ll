; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact < %s | FileCheck %s

target datalayout = "e-m:e-P1-p:32:16:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i16:16-i32:16-A2-n8:16-S16"

define ptr @cs_to_default(ptr addrspace(7) %p) {
; CHECK-LABEL: cs_to_default:
; CHECK: %cs
; CHECK: retw
  %q = addrspacecast ptr addrspace(7) %p to ptr
  ret ptr %q
}

define ptr addrspace(7) @default_to_cs(ptr %p) {
; CHECK-LABEL: default_to_cs:
; CHECK: retw
  %q = addrspacecast ptr %p to ptr addrspace(7)
  ret ptr addrspace(7) %q
}

define ptr addrspace(7) @huge_to_cs(ptr addrspace(4) %p) {
; CHECK-LABEL: huge_to_cs:
; CHECK: %cs
; CHECK: retw
  %q = addrspacecast ptr addrspace(4) %p to ptr addrspace(7)
  ret ptr addrspace(7) %q
}
