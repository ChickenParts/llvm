; RUN: llc -mtriple=i386-unknown-none-elf -mcpu=i386 < %s | FileCheck %s

declare i32 @llvm.x86.read.cr0()
declare i32 @llvm.x86.read.cr4()

define i32 @read_cr0() {
  %value = call i32 @llvm.x86.read.cr0()
  ret i32 %value
}

define i32 @read_cr4() {
  %value = call i32 @llvm.x86.read.cr4()
  ret i32 %value
}

define void @discard_cr0() {
  %value = call i32 @llvm.x86.read.cr0()
  ret void
}

define void @discard_cr4() {
  %value = call i32 @llvm.x86.read.cr4()
  ret void
}

; Check both the result-producing and result-discarding forms. The latter
; ensures the side-effecting reads are not removed when their values are dead.
; CHECK-LABEL: read_cr0:
; CHECK: movl %cr0, %eax
; CHECK-LABEL: read_cr4:
; CHECK: movl %cr4, %eax
; CHECK-LABEL: discard_cr0:
; CHECK: movl %cr0, %eax
; CHECK-LABEL: discard_cr4:
; CHECK: movl %cr4, %eax
