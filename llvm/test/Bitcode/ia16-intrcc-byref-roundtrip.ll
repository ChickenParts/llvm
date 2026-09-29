; RUN: llvm-as < %s | llvm-dis | FileCheck %s
; RUN: llvm-as < %s | opt -passes=verify -S | FileCheck %s

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:16-i64:16:16-f32:16:16-f64:16:16-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-none-omf"

%struct.ia16_interrupt_frame = type { i16, i16, i16 }

; CHECK-LABEL: define x86_intrcc void @irq(ptr addrspace(2) byref(%struct.ia16_interrupt_frame) %frame) addrspace(1) {
; CHECK: ret void
define x86_intrcc void @irq(ptr addrspace(2) byref(%struct.ia16_interrupt_frame) %frame) addrspace(1) {
  ret void
}
