; RUN: llvm-dis < %S/Inputs/stackprotector-legacy.bc | FileCheck %s
; RUN: llvm-as < %s | llvm-dis | FileCheck %s
;
; Bitcode input was generated with the original non-overloaded intrinsic.
; Both legacy textual IR and legacy bitcode must upgrade to the overloaded form.

declare void @llvm.stackprotector(ptr, ptr)

define void @legacy(ptr %guard) {
  %slot = alloca ptr
  call void @llvm.stackprotector(ptr %guard, ptr %slot)
  ret void
}

; CHECK-DAG: call void @llvm.stackprotector.p0(ptr %guard, ptr %slot)
; CHECK-DAG: declare void @llvm.stackprotector.p0(ptr, ptr)
