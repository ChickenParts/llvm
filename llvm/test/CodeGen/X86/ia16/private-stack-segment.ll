; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s

target triple = "ia16-pc-msdos"
@bottom = external global [0 x i8], align 2
@top = external global [0 x i8], align 2
@scratch = external global [12 x i8], align 2

define x86_intrcc void @private_low(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
  ret void
}
attributes #0 = { nounwind "ia16-private-stack"
  "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top"
  "ia16-private-stack-scratch"="scratch" "ia16-private-stack-segment"="low"
  "ia16-loadds" "ia16-loadds-segment"="low" }

; CHECK-LABEL: private_low:
; CHECK: pushfw
; CHECK-NEXT: cli
; CHECK: movw $"low!"@SEG16, %ax
; CHECK: movw %ax, %es
; CHECK: %es:{{.*}}scratch
; CHECK: movw %ax, %ss
; CHECK-NEXT: movw %bx, %sp
; CHECK: %ss:{{.*}}scratch
; CHECK: iretw
