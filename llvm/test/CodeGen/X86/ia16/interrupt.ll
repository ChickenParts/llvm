; RUN: llc -mtriple=ia16 -mcpu=8086 -O1 < %s | FileCheck %s

; Basic interrupt handler: should save all GPRs + segment regs, use IRET.
define x86_intrcc void @timer_isr() {
; CHECK-LABEL: timer_isr:
; CHECK:       pushw %bp
; CHECK:       pushw %di
; CHECK:       pushw %si
; CHECK:       pushw %bx
; CHECK:       pushw %dx
; CHECK:       pushw %cx
; CHECK:       pushw %ax
; CHECK:       pushw %ds
; CHECK:       pushw %es
; CHECK:       popw %es
; CHECK:       popw %ds
; CHECK:       popw %ax
; CHECK:       popw %cx
; CHECK:       popw %dx
; CHECK:       popw %bx
; CHECK:       popw %si
; CHECK:       popw %di
; CHECK:       popw %bp
; CHECK:       iretw
  ret void
}

; Interrupt handler that does work: verify register save/restore around body.
@counter = external global i16

define x86_intrcc void @timer_isr_work() {
; CHECK-LABEL: timer_isr_work:
; CHECK:       pushw %bp
; CHECK:       pushw %di
; CHECK:       pushw %si
; CHECK:       pushw %bx
; CHECK:       pushw %dx
; CHECK:       pushw %cx
; CHECK:       pushw %ax
; CHECK:       pushw %ds
; CHECK:       pushw %es
; CHECK:       incw counter
; CHECK:       popw %es
; CHECK:       popw %ds
; CHECK:       popw %ax
; CHECK:       popw %cx
; CHECK:       popw %dx
; CHECK:       popw %bx
; CHECK:       popw %si
; CHECK:       popw %di
; CHECK:       popw %bp
; CHECK:       iretw
  %val = load volatile i16, ptr @counter
  %inc = add i16 %val, 1
  store volatile i16 %inc, ptr @counter
  ret void
}
