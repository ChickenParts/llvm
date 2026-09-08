; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -filetype=obj < %s -o %t.obj
;
; Size optimization must not materialize 16-bit +/-1 through 32-bit registers,
; or send small aggregate operations through the flat 32-bit REP lowering.
; The object runs retain the real 8086 instruction-floor checks.
; CHECK-LABEL: one:
; CHECK: movw $1, %ax
; CHECK: retw
; CHECK-LABEL: minus_one:
; CHECK: movw $-1, %ax
; CHECK: retw
; CHECK-LABEL: copy14:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw
; CHECK: retw
; CHECK-LABEL: zero32:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw
; CHECK: retw

target triple = "ia16-none-elf"
define i16 @one() minsize { ret i16 1 }
define i16 @minus_one() minsize { ret i16 -1 }
define void @copy14(ptr %dst, ptr %src) minsize {
 call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src, i16 14, i1 false)
 ret void
}
define void @zero32(ptr %dst) minsize {
 call void @llvm.memset.p0.i16(ptr align 2 %dst, i8 0, i16 32, i1 false)
 ret void
}
declare void @llvm.memcpy.p0.p0.i16(ptr, ptr, i16, i1 immarg)
declare void @llvm.memset.p0.i16(ptr, i8, i16, i1 immarg)

; Keep explicit near-data pointers in AS2 through both transfer directions.
; CHECK-LABEL: copy_near_to_data:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw
; CHECK: retw
define void @copy_near_to_data(ptr %dst, ptr addrspace(2) %src) minsize {
 call void @llvm.memcpy.p0.p2.i16(ptr align 2 %dst, ptr addrspace(2) align 2 %src, i16 14, i1 false)
 ret void
}
; CHECK-LABEL: copy_data_to_near:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw
; CHECK: retw
define void @copy_data_to_near(ptr addrspace(2) %dst, ptr %src) minsize {
 call void @llvm.memcpy.p2.p0.i16(ptr addrspace(2) align 2 %dst, ptr align 2 %src, i16 14, i1 false)
 ret void
}
; CHECK-LABEL: zero_near:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw
; CHECK: retw
define void @zero_near(ptr addrspace(2) %dst) minsize {
 call void @llvm.memset.p2.i16(ptr addrspace(2) align 2 %dst, i8 0, i16 32, i1 false)
 ret void
}
declare void @llvm.memcpy.p0.p2.i16(ptr, ptr addrspace(2), i16, i1 immarg)
declare void @llvm.memcpy.p2.p0.i16(ptr addrspace(2), ptr, i16, i1 immarg)
declare void @llvm.memset.p2.i16(ptr addrspace(2), i8, i16, i1 immarg)

; Frame-index destinations must retain SS-relative stack addressing.
; CHECK-LABEL: copy_to_local:
; CHECK-NOT: call
; CHECK-NOT: rep
; CHECK: movw %{{[a-z]+}}, -{{[0-9]+}}(%bp)
; CHECK: retw
define i16 @copy_to_local(ptr %src) minsize {
 %local = alloca [14 x i8], align 2, addrspace(2)
 call void @llvm.memcpy.p2.p0.i16(ptr addrspace(2) align 2 %local, ptr align 2 %src, i16 14, i1 false)
 %r = load volatile i16, ptr addrspace(2) %local, align 2
 ret i16 %r
}
