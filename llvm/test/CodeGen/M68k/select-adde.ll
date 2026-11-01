; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: f:
; CHECK: move.l (48,%sp), [[X:%d[0-7]]]
; CHECK: move.l [[X]], [[HIGH:%d[0-7]]]
; CHECK: asr.l {{%d[0-7]}}, [[HIGH]]
; CHECK: moveq #0, [[ZERO:%d[0-7]]]
; CHECK: move.l [[X]], [[LOW1:%d[0-7]]]
; CHECK-NEXT: add.l #573372, [[LOW1]]
; CHECK-NEXT: move.w %ccr, [[SAVED:%d[0-7]]]
; CHECK-NEXT: move.l [[HIGH]], [[HIGH1:%d[0-7]]]
; CHECK-NEXT: move.w [[SAVED]], %ccr
; CHECK-NEXT: addx.l [[ZERO]], [[HIGH1]]
; CHECK-NEXT: move.l [[X]], [[LOW2:%d[0-7]]]
; CHECK-NEXT: add.l #719468, [[LOW2]]
; CHECK-NEXT: addx.l [[HIGH]], [[ZERO]]
; CHECK: cmpi.b #0, [[COND:%d[0-7]]]
; CHECK-NEXT: move.w %ccr, [[COND]]
; CHECK-NEXT: move.l [[LOW2]], [[SELECTED:%a[0-6]]]
; CHECK-NEXT: move.w [[COND]], %ccr
; CHECK-NEXT: bne [[LOW_DONE:\.LBB[0-9_]+]]
; CHECK: move.l [[LOW1]], [[SELECTED]]
; CHECK: [[LOW_DONE]]:
; CHECK-NEXT: bne [[HIGH_DONE:\.LBB[0-9_]+]]
; CHECK: move.l [[HIGH1]], [[ZERO]]
; CHECK: [[HIGH_DONE]]:
; CHECK-NEXT: move.l [[SELECTED]], (4,%sp)
; CHECK-NEXT: move.l [[ZERO]], (%sp)
; CHECK: jsr {{.*}}__divdi3
; CHECK: rts
define i32 @f(i32 %x) {
  %wide = sext i32 %x to i64
  %cmp = icmp sgt i64 %wide, -719469
  %a = add nsw i64 %wide, 719468
  %b = add nuw nsw i64 %wide, 573372
  %result = select i1 %cmp, i64 %a, i64 %b
  %d = sdiv i64 %result, 146097
  %n = trunc i64 %d to i32
  %low = trunc i64 %a to i32
  %r = add i32 %n, %low
  ret i32 %r
}
