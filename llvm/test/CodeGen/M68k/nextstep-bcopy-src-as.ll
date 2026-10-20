; RUN: not --crash llc -mtriple=m68k-apple-nextstep3.1 -mcpu=M68040 -O0 \
; RUN:   -disable-tail-calls -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=ERROR

; A source in a non-default address space cannot be passed to NeXT's bcopy
; helper, whose arguments are ordinary address-space-0 pointers. Let generic
; lowering preserve its address-space diagnostic.
define void @copy_from_addrspace1(ptr %dst, ptr addrspace(1) %src, i32 %size) {
entry:
  call void @llvm.memcpy.p0.p1.i32(ptr %dst, ptr addrspace(1) %src,
                                   i32 %size, i1 false)
  ret void
}

declare void @llvm.memcpy.p0.p1.i32(ptr nocapture writeonly,
                                    ptr addrspace(1) nocapture readonly,
                                    i32, i1 immarg)

; ERROR: LLVM ERROR: cannot lower memory intrinsic in address space 1
