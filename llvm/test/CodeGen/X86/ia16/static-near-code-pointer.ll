; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small %s -o %t.s
; RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t.s -o %t.roundtrip.o
; RUN: llvm-readobj -r %t.roundtrip.o | FileCheck %s

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
declare void @near() addrspace(1)
declare void @explicit_near() addrspace(5)
@ptr = global ptr addrspace(3) addrspacecast (ptr addrspace(1) @near to ptr addrspace(3))
@integer = global i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(5) @explicit_near to ptr addrspace(3)) to i32)
; CHECK: R_386_16 near
; CHECK-NEXT: {{.*}}R_386_SUB16 near!
; CHECK-NEXT: {{.*}}R_386_SEG16 near!
; CHECK: R_386_16 explicit_near
; CHECK-NEXT: {{.*}}R_386_SUB16 explicit_near!
; CHECK-NEXT: {{.*}}R_386_SEG16 explicit_near!
