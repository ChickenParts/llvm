; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
;
; Segmented memory intrinsics must be expanded before SelectionDAG. Exercise
; same- and cross-address-space copies, overlap-aware memmove dispatch, inline
; forms, volatile operations, wide lengths, explicit near data (AS2), far data
; (AS3), and normalized huge data (AS4).

declare void @llvm.memcpy.p3.p0.i16(ptr addrspace(3) nocapture writeonly,
                                    ptr nocapture readonly, i16, i1 immarg)
declare void @llvm.memcpy.p3.p3.i16(ptr addrspace(3) nocapture writeonly,
                                    ptr addrspace(3) nocapture readonly,
                                    i16, i1 immarg)
declare void @llvm.memcpy.inline.p3.p2.i16(
    ptr addrspace(3) nocapture writeonly, ptr addrspace(2) nocapture readonly,
    i16 immarg, i1 immarg)
declare void @llvm.memmove.p3.p0.i16(ptr addrspace(3) nocapture writeonly,
                                     ptr nocapture readonly, i16, i1 immarg)
declare void @llvm.memmove.p0.p3.i16(ptr nocapture writeonly,
                                     ptr addrspace(3) nocapture readonly,
                                     i16, i1 immarg)
declare void @llvm.memmove.p3.p3.i16(ptr addrspace(3) nocapture writeonly,
                                     ptr addrspace(3) nocapture readonly,
                                     i16, i1 immarg)
declare void @llvm.memmove.p3.p0.i64(ptr addrspace(3) nocapture writeonly,
                                     ptr nocapture readonly, i64, i1 immarg)
declare void @llvm.memmove.p4.p0.i16(ptr addrspace(4) nocapture writeonly,
                                     ptr nocapture readonly, i16, i1 immarg)
declare void @llvm.memmove.p0.p4.i16(ptr nocapture writeonly,
                                     ptr addrspace(4) nocapture readonly,
                                     i16, i1 immarg)
declare void @llvm.memset.p3.i16(ptr addrspace(3) nocapture writeonly, i8,
                                 i16, i1 immarg)
declare void @llvm.memset.inline.p4.i16(ptr addrspace(4) nocapture writeonly,
                                        i8, i16 immarg, i1 immarg)

define void @copy_near_to_far(ptr addrspace(3) %dst, ptr %src, i16 %len) #0 {
  call void @llvm.memcpy.p3.p0.i16(ptr addrspace(3) align 1 %dst,
                                   ptr align 1 %src, i16 %len, i1 false)
  ret void
}

define void @copy_far_to_far(ptr addrspace(3) %dst, ptr addrspace(3) %src,
                             i16 %len) #0 {
  call void @llvm.memcpy.p3.p3.i16(ptr addrspace(3) align 1 %dst,
                                   ptr addrspace(3) align 1 %src,
                                   i16 %len, i1 false)
  ret void
}

define void @copy_explicit_near_to_far_inline(ptr addrspace(3) %dst,
                                               ptr addrspace(2) %src) #0 {
  call void @llvm.memcpy.inline.p3.p2.i16(
      ptr addrspace(3) align 1 %dst, ptr addrspace(2) align 1 %src,
      i16 12, i1 false)
  ret void
}

define void @move_near_to_far(ptr addrspace(3) %dst, ptr %src,
                              i16 %len) #0 {
  call void @llvm.memmove.p3.p0.i16(ptr addrspace(3) align 1 %dst,
                                    ptr align 1 %src, i16 %len, i1 false)
  ret void
}

define void @move_far_to_far_aliasable(ptr addrspace(3) %dst,
                                       ptr addrspace(3) %src,
                                       i16 %len) #0 {
  call void @llvm.memmove.p3.p3.i16(ptr addrspace(3) align 1 %dst,
                                    ptr addrspace(3) align 1 %src,
                                    i16 %len, i1 false)
  ret void
}

define void @move_far_to_near_volatile(ptr %dst, ptr addrspace(3) %src,
                                       i16 %len) #0 {
  call void @llvm.memmove.p0.p3.i16(ptr align 1 %dst,
                                    ptr addrspace(3) align 1 %src,
                                    i16 %len, i1 true)
  ret void
}

define void @move_near_to_far_wide_length(ptr addrspace(3) %dst, ptr %src,
                                          i64 %len) #0 {
  call void @llvm.memmove.p3.p0.i64(ptr addrspace(3) align 1 %dst,
                                    ptr align 1 %src, i64 %len, i1 false)
  ret void
}

define void @move_near_to_huge(ptr addrspace(4) %dst, ptr %src,
                               i16 %len) #0 {
  call void @llvm.memmove.p4.p0.i16(ptr addrspace(4) align 1 %dst,
                                    ptr align 1 %src, i16 %len, i1 false)
  ret void
}

define void @move_huge_to_near(ptr %dst, ptr addrspace(4) %src,
                               i16 %len) #0 {
  call void @llvm.memmove.p0.p4.i16(ptr align 1 %dst,
                                    ptr addrspace(4) align 1 %src,
                                    i16 %len, i1 false)
  ret void
}

define void @set_far(ptr addrspace(3) %dst, i8 %value, i16 %len) #0 {
  call void @llvm.memset.p3.i16(ptr addrspace(3) align 1 %dst, i8 %value,
                                i16 %len, i1 true)
  ret void
}

define void @set_huge_inline(ptr addrspace(4) %dst, i8 %value) #0 {
  call void @llvm.memset.inline.p4.i16(ptr addrspace(4) align 1 %dst,
                                       i8 %value, i16 31, i1 false)
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
