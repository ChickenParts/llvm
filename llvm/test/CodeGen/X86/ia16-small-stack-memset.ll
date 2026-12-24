; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -O2 -filetype=obj %s -o %t.obj

target triple = "ia16-pc-msdos"

declare void @llvm.memset.p2.i64(ptr addrspace(2), i8, i64, i1 immarg)
declare void @llvm.memset.p0.i16(ptr, i8, i16, i1 immarg)

; A wide intrinsic length does not require a wide runtime loop counter for a
; constant-sized, aligned stack aggregate.
define void @zero18(ptr addrspace(2) %p) minsize {
  call void @llvm.memset.p2.i64(ptr addrspace(2) align 2 %p, i8 0, i64 18, i1 false)
  ret void
}
; CHECK-LABEL: zero18:
; CHECK-NOT: adcw
; CHECK: pushw %di
; CHECK: movw %es, %[[SAVED:[a-z]+]]
; CHECK: pushw %ss
; CHECK-NEXT: popw %es
; CHECK: xorw %ax, %ax
; CHECK: cld
; CHECK-NOT: movb
; CHECK: movw $9, %cx
; CHECK: rep;stosw
; CHECK-NOT: movb
; CHECK: movw %[[SAVED]], %es
; CHECK: popw %di
; CHECK-NEXT: popw %bp
; CHECK-NOT: jne
; CHECK: retw

; Volatile intrinsics retain byte-sized accesses and their original ordering.
define void @volatile18(ptr addrspace(2) %p) minsize {
  call void @llvm.memset.p2.i64(ptr addrspace(2) align 2 %p, i8 0, i64 18, i1 true)
  ret void
}
; CHECK-LABEL: volatile18:
; CHECK-NOT: adcw
; CHECK: movb $0, %ss:
; CHECK-NOT: adcw
; CHECK: retw

define void @odd17(ptr addrspace(2) %p) minsize {
  call void @llvm.memset.p2.i64(ptr addrspace(2) align 2 %p, i8 90, i64 17, i1 false)
  ret void
}
; CHECK-LABEL: odd17:
; CHECK: movw $23130, %ax
; CHECK: movw $8, %cx
; CHECK: rep;stosw
; CHECK: movb $90, %ss:16(
; CHECK: retw

define void @unaligned18(ptr addrspace(2) %p) minsize {
  call void @llvm.memset.p2.i64(ptr addrspace(2) %p, i8 0, i64 18, i1 false)
  ret void
}
; CHECK-LABEL: unaligned18:
; An unknown start alignment still permits word stores on 8086. Nine words
; cover all eighteen bytes without a wider loop counter.
; CHECK: pushw %di
; CHECK: movw %es, %[[SAVED:[a-z]+]]
; CHECK: pushw %ss
; CHECK-NEXT: popw %es
; CHECK: xorw %ax, %ax
; CHECK: cld
; CHECK: movw $9, %cx
; CHECK: rep;stosw
; CHECK: movw %[[SAVED]], %es
; CHECK: popw %di
; CHECK-NEXT: popw %bp
; CHECK: retw

define void @near18(ptr %p) minsize {
  call void @llvm.memset.p0.i16(ptr align 2 %p, i8 0, i16 18, i1 false)
  ret void
}
; CHECK-LABEL: near18:
; CHECK: pushw %ds
; CHECK: popw %es
; CHECK: rep;stosw
; CHECK: retw
