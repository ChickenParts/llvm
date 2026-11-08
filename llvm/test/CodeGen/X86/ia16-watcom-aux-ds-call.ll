; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
; Capture a far result before restoring the caller's original DS.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
declare x86_watcallcc ptr addrspace(3) @asm_roundtrip(ptr addrspace(3)) #0
define ptr addrspace(3) @roundtrip(ptr addrspace(3) %p) {
; CHECK-LABEL: roundtrip:
; CHECK: movw %ds,
; CHECK: movw {{%[a-z]+}}, %ds
; CHECK: {{l?callw.*asm_roundtrip}}
; CHECK: movw %ds,
; CHECK: movw {{%[a-z]+}}, %ds
; CHECK: {{l?retw}}
  %r = call x86_watcallcc ptr addrspace(3) @asm_roundtrip(ptr addrspace(3) %p) #0
  ret ptr addrspace(3) %r
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "watcom_value_regs"="bx,ds" }

declare x86_watcallcc void @asm_change_ds() #1
define void @change_ds() {
; CHECK-LABEL: change_ds:
; CHECK: movw %ds,
; CHECK: {{l?callw.*asm_change_ds}}
; CHECK: movw {{%[a-z]+}}, %ds
; CHECK: {{l?retw}}
  call x86_watcallcc void @asm_change_ds() #1
  ret void
}
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ds" }
