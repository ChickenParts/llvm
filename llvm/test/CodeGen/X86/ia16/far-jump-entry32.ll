; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small -O0 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small -O2 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=O2

target triple = "ia16-pc-msdos"

define void @far_jump_entry(ptr addrspace(2) %state) noreturn #0 {
entry:
  unreachable
}

attributes #0 = { noinline noipa nounwind "disable-tail-calls"="true"
                   "ia16-far-jump-entry32"="1"
                   "ia16-far-jump-entry32-stack-top"="__far_jump_stack_top"
                   "ia16-far-jump-entry32-data-segment"="1"
                   "ia16-far-jump-entry32-stack-segment"="1"
                   "target-cpu"="i386"
                   "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }

; The sequence captures flags, full GPRs, and six segments in exactly 48 bytes
; below incoming SP. It never inspects a CALL/interrupt frame and has no return.
; O0-LABEL: far_jump_entry:
; O0:       pushfl
; O0-NEXT:  cli
; O0-NEXT:  pushal
; O0-NEXT:  pushw %ds
; O0-NEXT:  pushw %es
; O0-NEXT:  pushw %fs
; O0-NEXT:  pushw %gs
; O0-NEXT:  pushw %ss
; O0-NEXT:  pushw %cs
; O0:       movw %ss:2(%bp), %ax
; O0:       movw %cs, %ax
; O0:       movw %ax, %ds
; O0:       movw %cs, %ax
; O0:       movw %ax, %es
; O0:       movw $__far_jump_stack_top, %di
; O0:       movw %ax, %ss
; O0-NEXT:  movzwl %bx, %esp
; O0:       movw $0, %ax
; O0-NEXT:  movw %ax, %fs
; O0-NEXT:  movw %ax, %gs
; O0-NEXT:  cld
; O0-NOT:   lretw
; O0-NOT:   iretw
; O0-NOT:   retw

; O2-LABEL: far_jump_entry:
; O2:       pushfl
; O2-NEXT:  cli
; O2-NEXT:  pushal
; O2-NOT:   lretw
; O2-NOT:   iretw
; O2-NOT:   retw
