; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68020 -mattr=-hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s
; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=-hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s

; Existing soft-float handling is not covered by the new hard-float raw node.
define i32 @soft_control(ptr %p) {
; CHECK-LABEL: name: soft_control
; CHECK-NOT: volatile load (s32) from %ir.p
; CHECK: volatile load (s8) from %ir.p
; CHECK: volatile load (s8) from %ir.p
; CHECK: volatile load (s8) from %ir.p
; CHECK: volatile load (s8) from %ir.p
; CHECK-NOT: volatile load (s32) from %ir.p
  %v = load volatile float, ptr %p, align 1
  %bits = bitcast float %v to i32
  ret i32 %bits
}
