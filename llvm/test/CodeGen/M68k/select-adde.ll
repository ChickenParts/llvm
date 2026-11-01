; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: f:
; CHECK: add.l #573372
; CHECK: addx.l
; CHECK: add.l #719468
; CHECK: addx.l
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
