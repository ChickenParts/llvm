; RUN: llc -mtriple=i386-pc-msdos -verify-machineinstrs < %s | FileCheck %s

declare void @llvm.x86.sti()
declare void @llvm.x86.cli()
declare i32 @llvm.x86.flags.read.u32()

; This reproduces the verifier failure reduced from CHKDPMI's VIF guest.
; The tail call has no preceding definition of the arithmetic flags.
define i32 @enable_at_entry() {
; CHECK-LABEL: enable_at_entry:
; CHECK: sti
; CHECK: retl
  tail call void @llvm.x86.sti()
  ret i32 0
}

define i32 @observe_if(i1 %enable) {
; CHECK-LABEL: observe_if:
; CHECK: pushfl
; CHECK: sti
; CHECK: pushfl
; CHECK: cli
; CHECK: pushfl
  %before = call i32 @llvm.x86.flags.read.u32()
  br i1 %enable, label %observe, label %exit

observe:
  call void @llvm.x86.sti()
  %enabled = call i32 @llvm.x86.flags.read.u32()
  call void @llvm.x86.cli()
  %disabled = call i32 @llvm.x86.flags.read.u32()
  %pair = xor i32 %enabled, %disabled
  br label %exit

exit:
  %changed = phi i32 [ 0, %0 ], [ %pair, %observe ]
  %result = xor i32 %before, %changed
  ret i32 %result
}
