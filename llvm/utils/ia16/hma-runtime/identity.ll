; A representable LLVM addrspacecast preserves physical address. The guest
; passes an FFFE:offset pointer aliasing an FFFF:offset-16 CS address.
target triple = "ia16-pc-msdos"

define i16 @identity_far_cs(i32 %packed) addrspace(1) {
  %far = inttoptr i32 %packed to ptr addrspace(3)
  %near = addrspacecast ptr addrspace(3) %far to ptr addrspace(7)
  %value = load volatile i16, ptr addrspace(7) %near, align 1
  ret i16 %value
}

declare void @llvm.memcpy.p2.p7.i16(ptr addrspace(2), ptr addrspace(7), i16, i1 immarg)
declare void @llvm.memmove.p7.p7.i16(ptr addrspace(7), ptr addrspace(7), i16, i1 immarg)
declare void @llvm.memset.p7.i16(ptr addrspace(7), i8, i16, i1 immarg)
declare void @llvm.memcpy.p7.p0.i16(ptr addrspace(7), ptr, i16, i1 immarg)
declare void @llvm.memmove.p7.p3.i16(ptr addrspace(7), ptr addrspace(3), i16, i1 immarg)

define void @copy_cs_to_ss(ptr addrspace(2) %dst, ptr addrspace(7) %src, i16 %n) addrspace(1) {
  call void @llvm.memcpy.p2.p7.i16(ptr addrspace(2) %dst, ptr addrspace(7) %src, i16 %n, i1 false)
  ret void
}

define void @move_cs(ptr addrspace(7) %dst, ptr addrspace(7) %src, i16 %n) addrspace(1) {
  call void @llvm.memmove.p7.p7.i16(ptr addrspace(7) %dst, ptr addrspace(7) %src, i16 %n, i1 false)
  ret void
}

define void @fill_cs(ptr addrspace(7) %dst, i8 %byte, i16 %n) addrspace(1) {
  call void @llvm.memset.p7.i16(ptr addrspace(7) %dst, i8 %byte, i16 %n, i1 false)
  ret void
}

define void @copy_default_to_cs(ptr addrspace(7) %dst, ptr %src, i16 %n) addrspace(1) {
  call void @llvm.memcpy.p7.p0.i16(ptr addrspace(7) %dst, ptr %src, i16 %n, i1 false)
  ret void
}

define void @move_far_to_cs(ptr addrspace(7) %dst, i32 %packed, i16 %n) addrspace(1) {
  %src = inttoptr i32 %packed to ptr addrspace(3)
  call void @llvm.memmove.p7.p3.i16(ptr addrspace(7) %dst, ptr addrspace(3) %src, i16 %n, i1 false)
  ret void
}
