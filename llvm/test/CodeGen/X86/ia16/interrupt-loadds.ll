; RUN: llc -mtriple=ia16 -mcpu=8086 -O0 < %s | FileCheck %s
; RUN: llc -mtriple=ia16 -mcpu=8086 -O2 < %s | FileCheck %s

@counter = external global i16

; Save the incoming DS before establishing the handler's small-model DS=CS.
; The temporary push/pop is 8086-compatible and must leave the save area intact.
define x86_intrcc void @loadds_handler() "ia16-loadds" {
; CHECK-LABEL: loadds_handler:
; CHECK: pushw %ds
; CHECK-NEXT: pushw %es
; CHECK-NEXT: pushw %cs
; CHECK-NEXT: popw %ds
; CHECK: cld
; CHECK: counter
; CHECK: popw %es
; CHECK-NEXT: popw %ds
; CHECK-NEXT: popw %ax
; CHECK: iretw
  store volatile i16 1, ptr @counter
  ret void
}

; Even a leaf interrupt establishes the C direction-flag contract. IRET restores
; the interrupted FLAGS; no extra saved flags word belongs in the stack frame.
define x86_intrcc void @leaf_handler() {
; CHECK-LABEL: leaf_handler:
; CHECK-NOT: pushw %cs
; CHECK-NOT: pushf
; CHECK: cld
; CHECK-NOT: popf
; CHECK: iretw
  ret void
}

; The backend attribute is deliberately scoped to interrupts.
define void @ordinary_function() "ia16-loadds" {
; CHECK-LABEL: ordinary_function:
; CHECK-NOT: pushw %cs
; CHECK-NOT: popw %ds
; CHECK-NOT: cld
; CHECK: retw
  ret void
}
