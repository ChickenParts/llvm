; RUN: llc -mtriple=m68k-apple-nextstep3.1 -mcpu=M68040 -O0 \
; RUN:   -disable-tail-calls < %s | FileCheck %s

; Non-default address spaces use the same pointer representation, so the
; NeXT bcopy fallback can preserve its source-first calling convention.
define void @copy_from_addrspace1(ptr %dst, ptr addrspace(1) %src, i32 %size) {
entry:
  call void @llvm.memcpy.p0.p1.i32(ptr %dst, ptr addrspace(1) %src,
                                   i32 %size, i1 false)
  ret void
}

declare void @llvm.memcpy.p0.p1.i32(ptr nocapture writeonly,
                                    ptr addrspace(1) nocapture readonly,
                                    i32, i1 immarg)

; CHECK: move.l (16,%sp), %d0
; CHECK-NEXT: move.l %d0, (4,%a0)
; CHECK-NEXT: move.l (20,%sp), %d0
; CHECK-NEXT: move.l %d0, (%a0)
; CHECK: jsr _bcopy
