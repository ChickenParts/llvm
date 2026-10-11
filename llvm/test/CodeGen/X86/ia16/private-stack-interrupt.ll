; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -stop-after=prolog-epilog < %s | FileCheck %s --check-prefix=MIR

target triple = "ia16-pc-msdos"

@__resident_stack_bottom = external global [0 x i8], align 2
@__resident_stack_top = external global [0 x i8], align 2
@__resident_irq_scratch = external global [16 x i8], align 2

define x86_intrcc void @private_handler(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
  ret void
}

attributes #0 = { nounwind "ia16-private-stack"
                   "ia16-private-stack-bottom"="__resident_stack_bottom"
                   "ia16-private-stack-top"="__resident_stack_top"
                   "ia16-private-stack-scratch"="__resident_irq_scratch" }

; CHECK-LABEL: private_handler:
; CHECK:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}+4
; CHECK:       pushfw
; CHECK-NEXT:  popw %ax
; CHECK:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}+10
; CHECK:       cli
; CHECK:       movw %sp, %ax
; CHECK:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}+2
; CHECK:       movw %ss, %ax
; CHECK:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}
; CHECK:       movw %cs, %ax
; CHECK-NEXT:  movw %ax, %ss
; CHECK-NEXT:  movw ${{.*}}__resident_stack_top{{.*}}-6, %sp
; CHECK:       movw %cs:{{.*}}__resident_irq_scratch{{.*}}+4, %ax
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; CHECK:       movw %cs:{{.*}}__resident_irq_scratch{{.*}}, %ax
; CHECK:       pushw %ds
; CHECK-NEXT:  pushw %es
; CHECK:       movw %ax, %es
; CHECK:       movw %cs:{{.*}}__resident_irq_scratch{{.*}}+2, %si
; CHECK:       movw %es:(%si), %ax
; CHECK:       movw %ax, %ss:2(%bp)
; CHECK:       movw %es:2(%si), %ax
; CHECK:       movw %ax, %ss:4(%bp)
; CHECK:       movw %es:4(%si), %ax
; CHECK:       movw %ax, %ss:6(%bp)
; CHECK:       popw %es
; CHECK-NEXT:  popw %ds
; CHECK:       movw %ss:-12(%bp), %ax
; CHECK:       movw %ss:-4(%bp), %si
; CHECK:       cld
; CHECK:       movw ${{.*}}__resident_irq_scratch{{.*}}, %di
; CHECK:       movw %cs:(%di), %dx
; CHECK:       movw %cs:2(%di), %bx
; CHECK:       movw %dx, %es
; CHECK:       movw %bx, %di
; CHECK:       subw $18, %di
; CHECK:       movw %bp, %si
; CHECK:       subw $16, %si
; CHECK:       movw %ss:(%si), %ax
; CHECK:       movw %ax, %es:(%di)
; CHECK:       cli
; CHECK-NEXT:  movw %dx, %ss
; CHECK-NEXT:  movw %di, %sp
; CHECK:       popw %es
; CHECK-NEXT:  popw %ds
; CHECK-NEXT:  popw %ax
; CHECK-NEXT:  popw %cx
; CHECK-NEXT:  popw %dx
; CHECK-NEXT:  popw %bx
; CHECK-NEXT:  popw %si
; CHECK-NEXT:  popw %di
; CHECK-NEXT:  popw %bp
; CHECK-NEXT:  iretw

; MIR-LABEL: name: private_handler
; MIR: IA16_PRIVATE_INTR_ENTRY
; MIR: IA16_PRIVATE_INTR_FRAME_COPY
; MIR: IA16_PRIVATE_INTR_EXIT
; MIR-NOT: POP16r
