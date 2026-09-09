; RUN: llc -mtriple=i386-unknown-linux-code16 -mattr=+sse2 < %s | FileCheck %s

; Ordinary code16 output may target modern x86 processors; the IA-16 CPU
; ceiling must not reject their instructions during assembly emission.
declare void @llvm.x86.sse2.pause()
define void @pause() {
; CHECK-LABEL: pause:
; CHECK: pause
  call void @llvm.x86.sse2.pause()
  ret void
}
