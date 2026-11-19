; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -emulated-tls -verify-each -verify-machineinstrs %s -o - | FileCheck %s

target datalayout = "e-m:e-P1-p:32:16:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

@value = thread_local addrspace(4) global i16 11, align 2
declare ptr addrspace(4) @llvm.threadlocal.address.p4(ptr addrspace(4))

; The intrinsic operand must keep identifying the TLS allocation, not a
; canonicalized huge-pointer computation, through every target IR pass.
define i16 @read_value() addrspace(1) {
  %tls = call ptr addrspace(4) @llvm.threadlocal.address.p4(ptr addrspace(4) @value)
  %far = addrspacecast ptr addrspace(4) %tls to ptr addrspace(3)
  %v = load i16, ptr addrspace(3) %far, align 2
  ret i16 %v
}
; CHECK-LABEL: read_value:
; CHECK: __emutls_get_address

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"compact"}
