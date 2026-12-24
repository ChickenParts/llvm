; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

declare ptr addrspace(2) @llvm.frameaddress.p2(i32)

define x86_ia16_far_callbackcc void @callback() addrspace(6) #0 {
; CHECK-LABEL: callback:
; CHECK-NOT: pushfw
; CHECK: pushw %bp
; CHECK: movw %sp, %bp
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
; BP-based operands default to SS; BX operands need the explicit override.
; CHECK: movw $4660, {{%ss:-16\(%bx\)|-16\(%bp\)}}
; CHECK: movw $22136, {{%ss:-2\(%bx\)|-2\(%bp\)}}
; CHECK-NEXT: popw %es
; CHECK-NEXT: popw %ds
; CHECK-NEXT: popw %ax
; CHECK-NEXT: popw %cx
; CHECK-NEXT: popw %dx
; CHECK-NEXT: popw %bx
; CHECK-NEXT: popw %si
; CHECK-NEXT: popw %di
; CHECK-NEXT: popw %bp
; CHECK: lretw
; CHECK-NOT: iretw
; CHECK-NOT: popfw
entry:
  %frame = call ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
  %es = getelementptr i16, ptr addrspace(2) %frame, i16 -8
  %di = getelementptr i16, ptr addrspace(2) %frame, i16 -1
  store volatile i16 4660, ptr addrspace(2) %es, align 2
  store volatile i16 22136, ptr addrspace(2) %di, align 2
  ret void
}

; The save frame is part of the callback ABI even when the first body does not
; happen to use the intrinsic.
define void @unused_frame() addrspace(6) #0 {
; CHECK-LABEL: unused_frame:
; CHECK: pushw %bp
; CHECK: movw %sp, %bp
; CHECK: pushw %di
; CHECK: pushw %ax
; CHECK: pushw %ds
; CHECK-NEXT: pushw %es
; CHECK: popw %es
; CHECK-NEXT: popw %ds
; CHECK: lretw
  ret void
}

; A normal far C function keeps the ordinary IA16 CSR and does not acquire the
; callback frame merely because its code pointer is AS6.
define void @ordinary_far() addrspace(6) {
; CHECK-LABEL: ordinary_far:
; CHECK-NOT: pushw %ax
; CHECK-NOT: pushw %ds
; CHECK-NOT: pushw %es
; CHECK: lretw
entry:
  ret void
}

attributes #0 = { "ia16-far-callback" "ia16-loadds" }

; The existing hardware interrupt ABI remains a separate calling convention
; and still consumes the real-mode hardware frame with IRET.
define x86_intrcc void @interrupt_handler() {
; CHECK-LABEL: interrupt_handler:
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
