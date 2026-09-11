; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -stop-after=prolog-epilog < %s | FileCheck %s --check-prefix=MIR

target triple = "ia16-pc-msdos"

@__resident_stack_bottom = external global [0 x i8], align 2
@__resident_stack_top = external global [0 x i8], align 2
@__resident_irq_scratch = external global [16 x i8], align 2
@tail_selector = external global i16, align 2
@saved_vector = external global i32, align 2

declare void @llvm.x86.ia16.iret.tailchain(i16, i16)

define x86_intrcc void @pure_tailchain(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
entry:
  %vector = load i32, ptr @saved_vector, align 2
  %offset = trunc i32 %vector to i16
  %shifted = lshr i32 %vector, 16
  %segment = trunc i32 %shifted to i16
  call void @llvm.x86.ia16.iret.tailchain(i16 %offset, i16 %segment)
  unreachable
}

define x86_intrcc void @conditional_tailchain(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
entry:
  %selector = load i16, ptr @tail_selector, align 2
  %take_tail = icmp eq i16 %selector, 0
  br i1 %take_tail, label %tail, label %return

tail:
  %vector = load i32, ptr @saved_vector, align 2
  %offset = trunc i32 %vector to i16
  %shifted = lshr i32 %vector, 16
  %segment = trunc i32 %shifted to i16
  call void @llvm.x86.ia16.iret.tailchain(i16 %offset, i16 %segment)
  unreachable

return:
  ret void
}

attributes #0 = { nounwind "ia16-private-stack"
                   "ia16-private-stack-bottom"="__resident_stack_bottom"
                   "ia16-private-stack-top"="__resident_stack_top"
                   "ia16-private-stack-scratch"="__resident_irq_scratch" }

; The terminal edge stages the packed vector, restores DF with IF/TF masked,
; and reaches the old handler through an indirect far jump.  The ordinary edge
; follows it and still returns through the private IRET path.
; CHECK-LABEL: pure_tailchain:
; CHECK:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}+6
; CHECK:       movw %dx, %cs:{{.*}}__resident_irq_scratch{{.*}}+8
; CHECK:       movw %cs:{{.*}}__resident_irq_scratch{{.*}}+10, %ax
; CHECK:       ljmpw *{{.*}}__resident_irq_scratch{{.*}}+6
; CHECK-LABEL: conditional_tailchain:
; CHECK-DAG:       movw %ax, %cs:{{.*}}__resident_irq_scratch{{.*}}+6
; CHECK-DAG:       movw %dx, %cs:{{.*}}__resident_irq_scratch{{.*}}+8
; CHECK-DAG:       movw %cs:{{.*}}__resident_irq_scratch{{.*}}+10, %ax
; CHECK-DAG:       ljmpw *{{.*}}__resident_irq_scratch{{.*}}+6
; CHECK-DAG:       iretw
; CHECK:           # -- End function

; MIR-LABEL: name: pure_tailchain
; MIR: IA16_PRIVATE_INTR_ENTRY
; MIR: IA16_PRIVATE_INTR_FRAME_COPY
; MIR: IA16_PRIVATE_INTR_TAILCHAIN
; MIR-LABEL: name: conditional_tailchain
; MIR: IA16_PRIVATE_INTR_ENTRY
; MIR: IA16_PRIVATE_INTR_FRAME_COPY
; MIR: IA16_PRIVATE_INTR_TAILCHAIN
; MIR: IA16_PRIVATE_INTR_EXIT
