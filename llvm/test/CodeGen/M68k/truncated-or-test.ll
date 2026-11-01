; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s

; The zero comparison of the low byte must use a two-result M68k OR node.
define i32 @h(i32 %x, i32 %y) {
; CHECK-LABEL: h:
; CHECK: move.l (12,%sp), [[X:%d[0-7]]]
; CHECK: move.l [[X]], [[A:%d[0-7]]]
; CHECK: and.l #255, [[A]]
; CHECK: move.l (16,%sp), [[Y:%d[0-7]]]
; CHECK: move.l [[Y]], [[B:%d[0-7]]]
; CHECK: and.l #255, [[B]]
; CHECK: cmp.l [[B]], [[A]]
; CHECK-NEXT: scs [[RESULT:%d[0-7]]]
; CHECK-NEXT: or.b [[X]], [[Y]]
; CHECK-NEXT: beq [[ZERO:\.LBB[0-9_]+]]
; CHECK: ext.w [[RESULT]]
; CHECK-NEXT: ext.l [[RESULT]]
; CHECK-NEXT: or.l #1, [[RESULT]]
; CHECK-NEXT: bra [[DONE:\.LBB[0-9_]+]]
; CHECK: [[ZERO]]:
; CHECK-NEXT: moveq #0, [[RESULT]]
; CHECK: [[DONE]]:
; CHECK: rts
  %or = or i32 %y, %x
  %masked = and i32 %or, 255
  %zero = icmp eq i32 %masked, 0
  %a = and i32 %x, 255
  %b = and i32 %y, 255
  %lt = icmp ult i32 %a, %b
  %v = select i1 %lt, i32 -1, i32 1
  %result = select i1 %zero, i32 0, i32 %v
  ret i32 %result
}
