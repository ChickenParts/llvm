; RUN: llc -mtriple=m68k -mcpu=M68040 -O0 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68020
; RUN: llc -mtriple=m68k -mcpu=M68040 -O1 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68020
; RUN: llc -mtriple=m68k -mcpu=M68000 -O1 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68000

; Any i32 operand can have its high bit set. The unsigned pair operation must
; interpret both inputs and return the remainder without a helper call.
; M68020-LABEL: urem_i32:
; M68020: divul.l {{.*}}, %d{{[0-7]}}:%d{{[0-7]}}
; M68020-NOT: __umodsi3
; M68000-LABEL: urem_i32:
; M68000: jsr __umodsi3
define i32 @urem_i32(i32 %a, i32 %b) {
  %r = urem i32 %a, %b
  ret i32 %r
}

; A concrete high-bit dividend catches accidental signed remainder lowering.
; M68020-LABEL: urem_i32_high_bit_dividend:
; M68020: divul.l {{.*}}, %d{{[0-7]}}:%d{{[0-7]}}
; M68020-NOT: __umodsi3
; M68000-LABEL: urem_i32_high_bit_dividend:
; M68000: jsr __umodsi3
define i32 @urem_i32_high_bit_dividend(i32 %b) {
  %r = urem i32 -1, %b
  ret i32 %r
}

; An explicit quotient/remainder result pair should use the same native
; operation once, including when the quotient and remainder are both live.
; M68020-LABEL: udivrem_i32:
; M68020: divul.l {{.*}}, %d{{[0-7]}}:%d{{[0-7]}}
; M68020-NOT: __udivsi3
; M68020-NOT: __umodsi3
define { i32, i32 } @udivrem_i32(i32 %a, i32 %b) {
  %q = udiv i32 %a, %b
  %r = urem i32 %a, %b
  %q0 = insertvalue { i32, i32 } poison, i32 %q, 0
  %qr = insertvalue { i32, i32 } %q0, i32 %r, 1
  ret { i32, i32 } %qr
}

; Keep an unsigned quotient-only operation on the existing scalar DIVU path.
; M68020-LABEL: udiv_i32:
; M68020: divu.l
; M68020-NOT: divul.l
; M68020-NOT: __udivsi3
define i32 @udiv_i32(i32 %a, i32 %b) {
  %q = udiv i32 %a, %b
  ret i32 %q
}

; Keep unrelated values live through the pair divide. Machine verification also
; checks the tied dividend/quotient and non-overlapping remainder constraints.
; M68020-LABEL: urem_live_i32:
; M68020: divul.l {{.*}}, %d{{[0-7]}}:%d{{[0-7]}}
; M68020: rts
; M68020-NOT: __umodsi3
define i32 @urem_live_i32(i32 %a, i32 %b, i32 %live0, i32 %live1,
                          i32 %live2, i32 %live3, i32 %live4, i32 %live5) {
  %r = urem i32 %a, %b
  %p0 = add i32 %live0, %live1
  %p1 = add i32 %live2, %live3
  %p2 = add i32 %live4, %live5
  %q0 = add i32 %p0, %p1
  %q1 = add i32 %q0, %p2
  %out = add i32 %r, %q1
  ret i32 %out
}
