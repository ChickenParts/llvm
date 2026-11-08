; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s
;
; The stack guard slot must remain in the alloca address space (SS), even
; when the guard itself is loaded from the default data address space (DS).

target datalayout = "e-m:e-p:16:16-p2:16:16-A2"

declare void @touch(ptr addrspace(2))

define i16 @protected(i16 %x) sspreq {
; CHECK-LABEL: protected:
; CHECK: movw __stack_chk_guard, %ax
; CHECK: movw %ax, -2(%bp)
; CHECK: cmpw -2(%bp), %ax
; CHECK: callw __stack_chk_fail
entry:
  %buf = alloca [16 x i8], addrspace(2)
  call void @touch(ptr addrspace(2) %buf)
  ret i16 %x
}
