; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s

target triple = "ia16-pc-msdos"
@bottom = external global [0 x i8], align 2
@top = external global [0 x i8], align 2
@scratch = external global [12 x i8], align 2

define x86_intrcc void @nested(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
  ret void
}
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }

; CHECK-LABEL: nested:
; CHECK: pushfw
; CHECK-NEXT: cli
; CHECK: movw %ax, %cs:{{.*}}scratch{{.*}}+4
; CHECK: movw %bx, %cs:{{.*}}scratch{{.*}}+6
; CHECK: movw %ax, %ss
; CHECK-NEXT: movw %bx, %sp
; CHECK: movw %ax, %ss:6(%bx)
; CHECK: movw %ax, %ss:8(%bx)
; CHECK: movw %ax, %ss:10(%bx)
; CHECK: cli
; BP-based operands default to SS, so the explicit override is optional.
; CHECK: movw {{(%ss:)?}}8(%bp), %dx
; CHECK: movw {{(%ss:)?}}10(%bp), %bx
; CHECK: movw %ss:22(%si), %ax
; CHECK-NEXT: movw %ax, %es:22(%di)
; CHECK: movw %dx, %ss
; CHECK-NEXT: movw %di, %sp
; CHECK: iretw
