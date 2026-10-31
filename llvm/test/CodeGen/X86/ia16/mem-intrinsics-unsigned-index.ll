; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=copy_default %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=COPY
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=set_far %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=SET
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=move_far %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=MOVE
;
; Lengths are unsigned. A valid i16 memory length can cross 32768 even though
; the destination's far-pointer index is i32. A plain i16 GEP sign-extends its
; index and incorrectly decrements the packed selector above that boundary.
target datalayout = "e-m:e-P1-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16-i32:16-i64:16-n8:16-A2-S16"
declare void @llvm.memcpy.p0.p0.i16(ptr, ptr, i16, i1 immarg)
declare void @llvm.memset.p3.i16(ptr addrspace(3), i8, i16, i1 immarg)
declare void @llvm.memmove.p3.p3.i16(ptr addrspace(3), ptr addrspace(3), i16, i1 immarg)
; COPY: %memtransfer.src.byte.index = zext i16 %memtransfer.idx to i32
; COPY: %memtransfer.dst.byte.index = zext i16 %memtransfer.idx to i32
define void @copy_default(ptr %dst, ptr %src, i16 %count) {
  call void @llvm.memcpy.p0.p0.i16(ptr %dst, ptr %src, i16 %count, i1 false)
  ret void
}
; SET: %memset.dst.byte.index = zext i16 %memset.idx to i32
define void @set_far(ptr addrspace(3) %dst, i16 %count) {
  call void @llvm.memset.p3.i16(ptr addrspace(3) %dst, i8 90, i16 %count, i1 false)
  ret void
}
; MOVE: zext i16 %memtransfer.prev to i32
; MOVE: zext i16 %memtransfer.idx to i32
define void @move_far(ptr addrspace(3) %dst, ptr addrspace(3) %src, i16 %count) {
  call void @llvm.memmove.p3.p3.i16(ptr addrspace(3) %dst, ptr addrspace(3) %src, i16 %count, i1 false)
  ret void
}
