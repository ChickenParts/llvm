; RUN: opt -mtriple=ia16-pc-msdos -passes='require<libcall-lowering-info>,stack-protector,verify' -S %s | FileCheck %s

target datalayout = "e-m:e-p:16:16-p2:16:16-A2"

declare void @touch(ptr addrspace(2))

define void @protected() sspreq {
; CHECK-LABEL: define void @protected
; CHECK: %StackGuardSlot = alloca ptr, align {{[0-9]+}}, addrspace(2)
; CHECK: call void @llvm.stackprotector.p2(ptr {{.*}}, ptr addrspace(2) %StackGuardSlot)
  %buf = alloca [16 x i8], addrspace(2)
  call void @touch(ptr addrspace(2) %buf)
  ret void
}
