; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small -O0 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small -O2 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=O2

target triple = "ia16-pc-msdos"

@__far_entry_stack_top = external global i8, align 2

define void @far_entry(ptr addrspace(2) %state) #0 {
entry:
  %flags = getelementptr i8, ptr addrspace(2) %state, i16 50
  %incoming_flags = load volatile i16, ptr addrspace(2) %flags, align 2
  %is_zero = icmp eq i16 %incoming_flags, 0
  br i1 %is_zero, label %return.zero, label %return.nonzero

return.zero:
  ret void

return.nonzero:
  ret void
}

attributes #0 = { noinline noipa nounwind "disable-tail-calls"="true"
                   "ia16-far-entry32-stack-top"="__far_entry_stack_top"
                   "target-cpu"="i386"
                   "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }

; Capture happens on the foreign stack before scratch-register use, while the
; function body starts with a normal near C frame on its owned CS stack.
; Each ordinary return rebuilds a temporary POPAD/POPF image below the saved
; caller frame and leaves through a real far return.
; O0-LABEL: far_entry:
; O0:       pushfw
; O0-NEXT:  cli
; O0-NEXT:  pushal
; O0:       movw $__far_entry_stack_top, %di
; O0:       cld
; O0:       movw %cs, %ax
; O0-NEXT:  movw %ax, %ds
; O0-NEXT:  movw %ax, %es
; O0:       movw %ax, %ss
; O0-NEXT:  movl %ebx, %esp
; O0:       pushw %di
; O0:       pushw $0
; O0:       popal
; O0:       popfw
; O0-NEXT:  lretw
; O0-NOT:   {{^[ ]*retw[ ]*$}}

; O2-LABEL: far_entry:
; O2:       pushfw
; O2-NEXT:  cli
; O2-NEXT:  pushal
; O2:       cld
; O2-NEXT:  movw %cs, %ax
; O2-NEXT:  movw %ax, %ds
; O2-NEXT:  movw %ax, %es
; O2:       movw %ax, %ss
; O2-NEXT:  movl %ebx, %esp
; O2:       popal
; O2:       popfw
; O2-NEXT:  lretw
; O2-NOT:   {{^[ ]*retw[ ]*$}}
