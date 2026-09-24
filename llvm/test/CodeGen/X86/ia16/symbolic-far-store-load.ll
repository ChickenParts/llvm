; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s

; A far load or store may follow two adjacent MOV16rm instructions that read
; fields from a global. The LES peephole can only compare immediate
; displacements, so symbolic displacements must use the ordinary expansion.

@state = external global [8 x i16]

declare i16 @llvm.x86.far.load.i16(i16, i16)
declare void @llvm.x86.far.store.i16(i16, i16, i16)

define i16 @far_load_from_nonadjacent_global_fields() {
; CHECK-LABEL: far_load_from_nonadjacent_global_fields:
; CHECK: movw {{.*}}state+6, %{{[a-z]+}}
; CHECK: movw {{.*}}state, %{{[a-z]+}}
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: movw %es:(%{{[a-z]+}}), %ax
; CHECK: retw
  %offset.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 3
  %segment.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 0
  %offset = load i16, ptr %offset.ptr
  %segment = load i16, ptr %segment.ptr
  %value = call i16 @llvm.x86.far.load.i16(i16 %segment, i16 %offset)
  ret i16 %value
}

define void @far_store_from_nonadjacent_global_fields(i16 %value) {
; CHECK-LABEL: far_store_from_nonadjacent_global_fields:
; CHECK: movw {{.*}}state+6, %{{[a-z]+}}
; CHECK: movw {{.*}}state, %{{[a-z]+}}
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: movw %{{[a-z]+}}, %es:(
; CHECK: retw
  %offset.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 3
  %segment.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 0
  %offset = load i16, ptr %offset.ptr
  %segment = load i16, ptr %segment.ptr
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %offset, i16 %value)
  ret void
}

define void @far_store_from_adjacent_global_fields(i16 %value) {
; CHECK-LABEL: far_store_from_adjacent_global_fields:
; CHECK: movw {{.*}}state, %{{[a-z]+}}
; CHECK: movw {{.*}}state+2, %{{[a-z]+}}
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: movw %{{[a-z]+}}, %es:(
; CHECK: retw
  %offset.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 0
  %segment.ptr = getelementptr inbounds [8 x i16], ptr @state, i16 0, i16 1
  %offset = load i16, ptr %offset.ptr
  %segment = load i16, ptr %segment.ptr
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %offset, i16 %value)
  ret void
}
