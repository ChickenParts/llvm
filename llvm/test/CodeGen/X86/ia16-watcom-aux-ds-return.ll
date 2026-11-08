; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
; DS results are installed after ordinary data accesses. Exact preservation can
; instead return the incoming DS unchanged while changing the offset in BX.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
define x86_watcallcc ptr addrspace(3) @result() #0 {
; CHECK-LABEL: result:
; CHECK: movw {{%[a-z]+}}, %ds
; CHECK: {{l?retw}}
  ret ptr addrspace(3) inttoptr (i32 1342195047 to ptr addrspace(3))
}
define x86_watcallcc ptr addrspace(3) @preserved(ptr addrspace(3) %p) #1 {
; CHECK-LABEL: preserved:
; CHECK: movw %ds, {{.*}}(%bp)
; CHECK: movw {{.*}}(%bp), %ds
; CHECK: {{l?retw}}
  %next = getelementptr i8, ptr addrspace(3) %p, i16 1
  ret ptr addrspace(3) %next
}
define x86_watcallcc ptr addrspace(3) @preserved_resident() #2 {
; CHECK-LABEL: preserved_resident:
; CHECK: movw %ds, {{.*}}(%bp)
; CHECK: movw {{.*}}(%bp), %ds
; CHECK: {{l?retw}}
  ret ptr addrspace(3) inttoptr (i32 536888679 to ptr addrspace(3))
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" }
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "watcom_value_regs"="bx,ds" "watcom_modify_exact"="bx" "ia16-loadds" "ia16-loadds-segment"="__resident_segment" }
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" "watcom_modify_exact"="bx" }
