; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK

target triple = "ia16-pc-msdos"

@saved_vector = external global i32, align 2
@serve = external global i16, align 2

declare void @llvm.x86.ia16.iret.tailchain(i16, i16)

define x86_intrcc void @hook(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
entry:
  %selector = load i16, ptr @serve, align 2
  %handled = icmp eq i16 %selector, 1
  br i1 %handled, label %handled.block, label %chain.block

handled.block:
  %flags.ptr = getelementptr inbounds [3 x i16], ptr addrspace(2) %frame, i16 0, i16 2
  store i16 514, ptr addrspace(2) %flags.ptr, align 2
  ret void

chain.block:
  %vector = load i32, ptr @saved_vector, align 2
  %offset = trunc i32 %vector to i16
  %shifted = lshr i32 %vector, 16
  %segment = trunc i32 %shifted to i16
  call void @llvm.x86.ia16.iret.tailchain(i16 %offset, i16 %segment)
  unreachable
}

; The ordinary return restores the edited IRET frame. The terminal edge uses a
; stack-local far pointer and RETF so the previous handler sees the original
; hardware frame at the original SS:SP.
; CHECK-LABEL: hook:
; CHECK:       pushfw
; CHECK-DAG:   lretw
; CHECK-DAG:   iretw

attributes #0 = { "ia16-iret-tailchain" }
