; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; An exact contract can return an unchanged ES segment while changing BX.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"

define x86_watcallcc ptr addrspace(3) @next(ptr addrspace(3) %p) #0 {
; CHECK-LABEL: next:
; CHECK: movw %sp, %bp
; CHECK-NOT: pushw
; CHECK: pushw %es
; CHECK: popw %es
; CHECK: retw
  %next = getelementptr i8, ptr addrspace(3) %p, i16 1
  ret ptr addrspace(3) %next
}
define x86_watcallcc void @clobber_es() #1 {
; CHECK-LABEL: clobber_es:
; CHECK: movw %sp, %bp
; CHECK-NOT: pushw
; CHECK: pushw %es
; CHECK: movw {{%[a-z]+}}, %es
; CHECK: popw %es
; CHECK: retw
  call void asm sideeffect "movw $0, %es", "r,~{es}"(i16 12288)
  ret void
}
define x86_watcallcc i1 @carry_with_es(i16 %v) #2 {
; CHECK-LABEL: carry_with_es:
; CHECK: pushw %es
; CHECK: negw
; CHECK-NEXT: negw
; CHECK: popw %es
; CHECK: retw
  %slot = alloca i16, addrspace(2)
  store volatile i16 %v, ptr addrspace(2) %slot
  %loaded = load volatile i16, ptr addrspace(2) %slot
  %result = icmp ne i16 %loaded, 0
  ret i1 %result
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="di,es" "watcom_value_regs"="bx,es" "watcom_modify_exact"="bx" }
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="bx" }
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ax" "watcom_value_cf"="bool" }
