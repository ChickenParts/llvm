; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s

; The zero comparison of the low byte must use a two-result M68k OR node.
define i32 @h(i32 %x, i32 %y) {
; CHECK-LABEL: h:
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
