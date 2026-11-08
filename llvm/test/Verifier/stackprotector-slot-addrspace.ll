; RUN: not opt -passes=verify -disable-output %s 2>&1 | FileCheck %s

declare void @llvm.stackprotector.p2(ptr, ptr addrspace(2))

define void @invalid(ptr %guard, ptr addrspace(2) %slot) {
  call void @llvm.stackprotector.p2(ptr %guard, ptr addrspace(2) %slot)
  ret void
}

; CHECK: llvm.stackprotector parameter #2 must resolve to an alloca.
