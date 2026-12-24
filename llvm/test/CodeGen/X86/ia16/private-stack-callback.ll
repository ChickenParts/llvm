; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s

target triple = "ia16-pc-msdos"
@bottom = external global [0 x i8], align 2
@top = external global [0 x i8], align 2
@scratch = external global [12 x i8], align 2

define x86_ia16_far_callbackcc void @callback() addrspace(6) #0 { ret void }
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }

; CHECK-LABEL: callback:
; CHECK: pushfw
; CHECK-NEXT: cli
; CHECK: movw %ax, %ss
; CHECK-NEXT: movw %bx, %sp
; CHECK: pushw %cs:{{.*}}scratch{{.*}}+10
; CHECK-NEXT: popfw
; CHECK: cld
; CHECK: cli
; BP-based operands default to SS, so the explicit override is optional.
; CHECK: movw {{(%ss:)?}}12(%bp), %ax
; CHECK: movw %ax, %cs:{{.*}}scratch{{.*}}+10
; CHECK: movw %dx, %ss
; CHECK-NEXT: movw %di, %sp
; CHECK: popw %bp
; CHECK-NEXT: pushw %cs:{{.*}}scratch{{.*}}+10
; CHECK-NEXT: popfw
; CHECK-NEXT: lretw
