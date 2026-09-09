; RUN: llc -mtriple=ia16 -mcpu=8086 -O0 < %s | FileCheck %s --check-prefixes=CHECK,O0
; RUN: llc -mtriple=ia16 -mcpu=8086 -O2 < %s | FileCheck %s --check-prefixes=CHECK,O2

; BP anchors the public saved-register context: ES at -16, DS at -14,
; AX at -12 through DI at -2, and the interrupted BP at 0.
define x86_intrcc void @fixed_local() "ia16-loadds" {
; CHECK-LABEL: fixed_local:
; CHECK: pushw %di
; CHECK-NEXT: pushw %si
; CHECK-NEXT: pushw %bx
; CHECK-NEXT: pushw %dx
; CHECK-NEXT: pushw %cx
; CHECK-NEXT: pushw %ax
; CHECK-NEXT: pushw %ds
; CHECK-NEXT: pushw %es
; CHECK-NEXT: pushw %cs
; CHECK-NEXT: popw %ds
; CHECK: movw $123, -18(%bp)
; CHECK: leaw -16(%bp), %sp
; CHECK-NEXT: popw %es
; CHECK-NEXT: popw %ds
; CHECK-NEXT: popw %ax
; CHECK: iretw
  %local = alloca i16, align 2, addrspace(2)
  store volatile i16 123, ptr addrspace(2) %local
  ret void
}

@n = external global i16
declare void @use(ptr addrspace(2))

define x86_intrcc void @dynamic_local() "ia16-loadds" {
; CHECK-LABEL: dynamic_local:
; CHECK: pushw %ds
; CHECK-NEXT: pushw %es
; CHECK-NEXT: pushw %cs
; CHECK-NEXT: popw %ds
; CHECK: cld
; CHECK: callw use
; CHECK-NOT: popw
; CHECK: leaw -16(%bp), %sp
; CHECK-NEXT: popw %es
; CHECK-NEXT: popw %ds
; CHECK-NEXT: popw %ax
; CHECK: iretw
  %size = load volatile i16, ptr @n
  %local = alloca i16, i16 %size, align 2, addrspace(2)
  call void @use(ptr addrspace(2) %local)
  ret void
}

; Outgoing call arguments and fixed locals must also leave the save area intact.
define x86_intrcc void @fixed_local_call() {
; CHECK-LABEL: fixed_local_call:
; CHECK: pushw %ax
; CHECK-NEXT: pushw %ds
; CHECK-NEXT: pushw %es
; CHECK: leaw -18(%bp),
; CHECK: callw use
; CHECK: leaw -16(%bp), %sp
; CHECK-NEXT: popw %es
; CHECK-NEXT: popw %ds
; CHECK-NEXT: popw %ax
; CHECK: iretw
  %local = alloca i16, align 2, addrspace(2)
  call void @use(ptr addrspace(2) %local)
  ret void
}

; Interrupt hardware frames always contain IP, CS, FLAGS at BP+2/+4/+6,
; including when the handler's code pointer is far. Ordinary far-call argument
; adjustment must not be applied to this frame.
define x86_intrcc void @far_code_frame(ptr addrspace(2) byref([3 x i16]) %frame) addrspace(6) {
; CHECK-LABEL: far_code_frame:
; O0: movb 6(%bp), [[FLAGS:%[a-d]l]]
; O0-NEXT: andb $-2, [[FLAGS]]
; O0-NEXT: movb [[FLAGS]], 6(%bp)
; O2: andb $-2, 6(%bp)
; CHECK: iretw
  %flags = getelementptr i16, ptr addrspace(2) %frame, i16 2
  %old = load i16, ptr addrspace(2) %flags, align 2
  %new = and i16 %old, -2
  store i16 %new, ptr addrspace(2) %flags, align 2
  ret void
}
