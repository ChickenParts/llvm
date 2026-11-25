; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs -filetype=asm %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -stop-before=x86-ia16-optimize-zero-stores %s -o %t-new.mir
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -passes=x86-ia16-optimize-zero-stores -verify-machineinstrs %t-new.mir -o - | FileCheck %s --check-prefix=MIR
; RUN: llc -enable-new-pm=0 -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -stop-before=x86-ia16-optimize-zero-stores %s -o %t-legacy.mir
; RUN: llc -enable-new-pm=0 -mtriple=ia16-pc-msdos -mcpu=8086 -run-pass=x86-ia16-optimize-zero-stores -verify-machineinstrs %t-legacy.mir -o - | FileCheck %s --check-prefix=MIR

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:32-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

; MIR-LABEL: name: stack_zero3
; MIR: %[[ZERO:[0-9]+]]:gr16 = MOV16r0
; MIR-COUNT-3: MOV16mr {{.*}}, %[[ZERO]]
; MIR-NOT: AND16mi
; MIR-LABEL: name: stack_zero2
; MIR-COUNT-2: AND16mi
; MIR-LABEL: name: stack_zero8
; MIR-NOT: AND16mi
; MIR-LABEL: name: stack_zero3_volatile
; MIR-NOT: REP_STOSW

declare void @llvm.memset.p2.i16(ptr addrspace(2), i8, i16, i1 immarg)
declare void @consume(ptr addrspace(2))

define void @stack_zero3() minsize optsize {
; CHECK-LABEL: stack_zero3:
; CHECK-NOT: andw $0
; CHECK: xorw %ax, %ax
; CHECK-COUNT-3: movw %ax, {{.*}}(%bp)
; CHECK-NOT: andw $0
; CHECK: callw consume
entry:
  %local = alloca [3 x i16], align 2, addrspace(2)
  call void @llvm.memset.p2.i16(ptr addrspace(2) align 2 %local,
                               i8 0, i16 6, i1 false)
  call void @consume(ptr addrspace(2) %local)
  ret void
}

define void @stack_zero2() minsize optsize {
; CHECK-LABEL: stack_zero2:
; CHECK-COUNT-2: andw $0,
; CHECK-NOT: xorw %ax, %ax
; CHECK: callw consume
entry:
  %local = alloca [2 x i16], align 2, addrspace(2)
  call void @llvm.memset.p2.i16(ptr addrspace(2) align 2 %local,
                               i8 0, i16 4, i1 false)
  call void @consume(ptr addrspace(2) %local)
  ret void
}

define void @stack_zero8() minsize optsize {
; CHECK-LABEL: stack_zero8:
; CHECK: rep;stosw
; CHECK-NOT: andw $0
; CHECK: callw consume
entry:
  %local = alloca [8 x i16], align 2, addrspace(2)
  call void @llvm.memset.p2.i16(ptr addrspace(2) align 2 %local,
                               i8 0, i16 16, i1 false)
  call void @consume(ptr addrspace(2) %local)
  ret void
}

define void @unaligned_zero20(ptr addrspace(2) %dst) minsize optsize {
; CHECK-LABEL: unaligned_zero20:
; CHECK: cld
; CHECK: rep;stosw
entry:
  call void @llvm.memset.p2.i16(ptr addrspace(2) align 1 %dst,
                               i8 0, i16 20, i1 false)
  ret void
}

define void @stack_zero3_volatile() minsize optsize {
; CHECK-LABEL: stack_zero3_volatile:
; CHECK-NOT: rep;stos
; CHECK: callw consume
entry:
  %local = alloca [3 x i16], align 2, addrspace(2)
  call void @llvm.memset.p2.i16(ptr addrspace(2) align 2 %local,
                               i8 0, i16 6, i1 true)
  call void @consume(ptr addrspace(2) %local)
  ret void
}
