; RUN: sed s/p:16:16/p:32:16/ %s | llc -mtriple=ia16-none-elf -verify-machineinstrs -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -verify-machineinstrs %s -o - | FileCheck %s
; Constant pool operands use DS; scalar spills use SS.
; CHECK-LABEL: pool:
; CHECK: movw	.LCPI{{[0-9_]+}}, %ax
; CHECK-LABEL: spill:
; CHECK: movw %ss:{{.*}}, %ax

target datalayout = "e-m:e-p:16:16-p2:16:16-p3:32:16:16:16-A2-n8:16-S16"
target triple = "ia16-none-elf"
define i16 @pool() {
  %r = call i16 asm sideeffect "movw $1, $0", "=r,m"(i16 42)
  ret i16 %r
}
define i16 @spill(i16 %x) {
  %r = call i16 asm sideeffect "movw $1, $0", "=r,m"(i16 %x)
  ret i16 %r
}
