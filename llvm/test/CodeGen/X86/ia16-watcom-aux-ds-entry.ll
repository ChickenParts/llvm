; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
; The incoming segment is captured before resident DS is installed and is
; restored on exit. The explicit selector supplies the resident data segment.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
@resident = external global i16
define x86_watcallcc i16 @entry(ptr addrspace(3) %p) #0 {
; CHECK-LABEL: entry:
; CHECK: movw %ds, {{.*}}(%bp)
; CHECK: movw {{.*}}, %ds
; CHECK: movw {{.*}}(%bp), %ds
; CHECK: {{l?retw}}
  %raw = ptrtoint ptr addrspace(3) %p to i32
  %high = lshr i32 %raw, 16
  %segment = trunc i32 %high to i16
  %global = load volatile i16, ptr @resident
  %result = xor i16 %segment, %global
  ret i16 %result
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "ia16-loadds" "ia16-loadds-segment"="__resident_segment" }

define x86_watcallcc i16 @entry_cs(ptr addrspace(3) %p) #1 {
; CHECK-LABEL: entry_cs:
; CHECK: movw %ds, {{.*}}(%bp)
; CHECK: pushw %cs
; CHECK: popw %ds
; CHECK: movw {{.*}}(%bp), %ds
; CHECK: {{l?retw}}
  %raw = ptrtoint ptr addrspace(3) %p to i32
  %high = lshr i32 %raw, 16
  %segment = trunc i32 %high to i16
  ret i16 %segment
}
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "ia16-loadds" }
