; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=copy_default %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=COPY
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=set_far %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=SET
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=move_far %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=MOVE
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=copy_huge %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=HUGE-COPY
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=set_huge %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=HUGE-SET
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O0 -print-after-all -filter-print-funcs=move_huge %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=HUGE-MOVE
;
; Lengths are unsigned. Far pointers now use a 16-bit offset index, while
; huge pointers retain a 32-bit index and require zero extension for counts
; above 32767. Neither representation may decrement the segment accidentally.
target datalayout = "e-m:e-P1-p:32:16:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-i16:16-i32:16-i64:16-n8:16-A2-S16"
declare void @llvm.memcpy.p0.p0.i16(ptr, ptr, i16, i1 immarg)
declare void @llvm.memset.p3.i16(ptr addrspace(3), i8, i16, i1 immarg)
declare void @llvm.memmove.p3.p3.i16(ptr addrspace(3), ptr addrspace(3), i16, i1 immarg)
; COPY: getelementptr i8, ptr %src, i16 %memtransfer.idx
; COPY: getelementptr i8, ptr %dst, i16 %memtransfer.idx
define void @copy_default(ptr %dst, ptr %src, i16 %count) {
  call void @llvm.memcpy.p0.p0.i16(ptr %dst, ptr %src, i16 %count, i1 false)
  ret void
}
; SET: getelementptr i8, ptr addrspace(3) %dst, i16 %memset.idx
define void @set_far(ptr addrspace(3) %dst, i16 %count) {
  call void @llvm.memset.p3.i16(ptr addrspace(3) %dst, i8 90, i16 %count, i1 false)
  ret void
}
; MOVE: getelementptr i8, ptr addrspace(3) %src, i16 %memtransfer.prev
; MOVE: getelementptr i8, ptr addrspace(3) %src, i16 %memtransfer.idx
define void @move_far(ptr addrspace(3) %dst, ptr addrspace(3) %src, i16 %count) {
  call void @llvm.memmove.p3.p3.i16(ptr addrspace(3) %dst, ptr addrspace(3) %src, i16 %count, i1 false)
  ret void
}

declare void @llvm.memcpy.p4.p4.i16(ptr addrspace(4), ptr addrspace(4), i16, i1 immarg)
declare void @llvm.memset.p4.i16(ptr addrspace(4), i8, i16, i1 immarg)
declare void @llvm.memmove.p4.p4.i16(ptr addrspace(4), ptr addrspace(4), i16, i1 immarg)
; HUGE-COPY: %memtransfer.src.byte.index = zext i16 %memtransfer.idx to i32
; HUGE-COPY: %memtransfer.dst.byte.index = zext i16 %memtransfer.idx to i32
define void @copy_huge(ptr addrspace(4) %dst, ptr addrspace(4) %src, i16 %count) {
  call void @llvm.memcpy.p4.p4.i16(ptr addrspace(4) %dst, ptr addrspace(4) %src, i16 %count, i1 false)
  ret void
}
; HUGE-SET: %memset.dst.byte.index = zext i16 %memset.idx to i32
define void @set_huge(ptr addrspace(4) %dst, i16 %count) {
  call void @llvm.memset.p4.i16(ptr addrspace(4) %dst, i8 90, i16 %count, i1 false)
  ret void
}
; HUGE-MOVE: zext i16 %memtransfer.prev to i32
; HUGE-MOVE: zext i16 %memtransfer.idx to i32
define void @move_huge(ptr addrspace(4) %dst, ptr addrspace(4) %src, i16 %count) {
  call void @llvm.memmove.p4.p4.i16(ptr addrspace(4) %dst, ptr addrspace(4) %src, i16 %count, i1 false)
  ret void
}
