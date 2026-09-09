; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -verify-machineinstrs -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

%Point = type { i16, i16 }
%Rect = type { i16, i16, i16, i16 }

define m68k_rtdcc %Point @pascal_implicit_point_result(i16 %v, i16 %h) {
; ASM-LABEL: pascal_implicit_point_result:
; ASM: adda.l #4, %sp
; ASM: rts
entry:
  %p0 = insertvalue %Point poison, i16 %v, 0
  %p1 = insertvalue %Point %p0, i16 %h, 1
  ret %Point %p1
}

define i16 @caller_implicit_point_result(i16 %v, i16 %h) {
; MIR-LABEL: name: caller_implicit_point_result
; MIR: ADJCALLSTACKDOWN 8, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_implicit_point_result
; MIR: ADJCALLSTACKUP 8, 4
entry:
  %result = call m68k_rtdcc %Point @pascal_implicit_point_result(
      i16 %v, i16 %h)
  %first = extractvalue %Point %result, 0
  ret i16 %first
}

define m68k_rtdcc %Rect @pascal_implicit_rect_result(i16 %top) {
; ASM-LABEL: pascal_implicit_rect_result:
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %r0 = insertvalue %Rect poison, i16 %top, 0
  %r1 = insertvalue %Rect %r0, i16 2, 1
  %r2 = insertvalue %Rect %r1, i16 3, 2
  %r3 = insertvalue %Rect %r2, i16 4, 3
  ret %Rect %r3
}

define i16 @caller_implicit_rect_result(i16 %top) {
; MIR-LABEL: name: caller_implicit_rect_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_implicit_rect_result
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc %Rect @pascal_implicit_rect_result(i16 %top)
  %first = extractvalue %Rect %result, 0
  ret i16 %first
}
