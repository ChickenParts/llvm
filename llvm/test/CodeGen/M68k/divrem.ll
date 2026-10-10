; RUN: llc -mtriple=m68k -mcpu=M68040 -O0 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68020
; RUN: llc -mtriple=m68k -mcpu=M68040 -O1 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68020
; RUN: llc -mtriple=m68k -mcpu=M68060 -O1 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68060
; RUN: llc -mtriple=m68k -mcpu=M68000 -O1 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=M68000

; M68020-LABEL: srem_i32:
; M68020: divsl.l
; M68020-NOT: __modsi3
; M68060-LABEL: srem_i32:
; M68060: divsl.l
; M68060-NOT: __modsi3
; M68000-LABEL: srem_i32:
; M68000: jsr __modsi3
define i32 @srem_i32(i32 %a, i32 %b) {
  %r = srem i32 %a, %b
  ret i32 %r
}

; Quotient-only must keep the Dr == Dq encoding fixed by #92.
; M68020-LABEL: sdiv_i32:
; M68020: divs.l
; M68020-NOT: divsl.l
; M68020-NOT: __divsi3
define i32 @sdiv_i32(i32 %a, i32 %b) {
  %q = sdiv i32 %a, %b
  ret i32 %q
}

; M68020-LABEL: divrem_i32:
; M68020: divsl.l
; M68020-NOT: __modsi3
; M68020-NOT: __divsi3
define { i32, i32 } @divrem_i32(i32 %a, i32 %b) {
  %q = sdiv i32 %a, %b
  %r = srem i32 %a, %b
  %q0 = insertvalue { i32, i32 } poison, i32 %q, 0
  %qr = insertvalue { i32, i32 } %q0, i32 %r, 1
  ret { i32, i32 } %qr
}

; The remainder output must remain distinct from Dq even when the quotient is
; dead, while unrelated values stay live through the divide.
; M68020-LABEL: srem_live_i32:
; M68020: divsl.l
; M68020: rts
; M68020-NOT: __modsi3
define i32 @srem_live_i32(i32 %a, i32 %b, i32 %live0, i32 %live1,
                          i32 %live2, i32 %live3, i32 %live4, i32 %live5) {
  %r = srem i32 %a, %b
  %p0 = add i32 %live0, %live1
  %p1 = add i32 %live2, %live3
  %p2 = add i32 %live4, %live5
  %q0 = add i32 %p0, %p1
  %q1 = add i32 %q0, %p2
  %out = add i32 %r, %q1
  ret i32 %out
}

; DIVSL condition codes describe the quotient operation, so comparisons of the
; remainder must test Dr after the divide.
; M68020-LABEL: srem_eq_zero_i32:
; M68020: divsl.l {{.*}}, [[ZERO_R:%d[0-7]]]:{{%d[0-7]}}
; M68020: cmpi.l #0, [[ZERO_R]]
; M68020: {{b(eq|ne)}}
; M68000-LABEL: srem_eq_zero_i32:
; M68000: jsr __modsi3
define i32 @srem_eq_zero_i32(i32 %a, i32 %b) {
  %r = srem i32 %a, %b
  %iszero = icmp eq i32 %r, 0
  br i1 %iszero, label %zero, label %nonzero
zero:
  ret i32 17
nonzero:
  ret i32 -3
}

; M68020-LABEL: srem_negative_i32:
; M68020: divsl.l {{.*}}, [[NEG_R:%d[0-7]]]:{{%d[0-7]}}
; M68020: cmpi.l #0, [[NEG_R]]
; M68020: {{b(mi|pl)}}
; M68000-LABEL: srem_negative_i32:
; M68000: jsr __modsi3
define i32 @srem_negative_i32(i32 %negative_dividend, i32 %divisor) {
  %r = srem i32 %negative_dividend, %divisor
  %isnegative = icmp slt i32 %r, 0
  br i1 %isnegative, label %negative, label %nonnegative
negative:
  ret i32 1
nonnegative:
  ret i32 0
}

; Keep the previously legal narrow signed quotient/remainder path intact while
; changing only i32 SREM and SDIVREM lowering.
; M68020-LABEL: sdivrem_i16:
; M68020: divs
; M68020-NOT: __modhi3
; M68020-NOT: __divhi3
define { i16, i16 } @sdivrem_i16(i16 %a, i16 %b) {
  %q = sdiv i16 %a, %b
  %r = srem i16 %a, %b
  %q0 = insertvalue { i16, i16 } poison, i16 %q, 0
  %qr = insertvalue { i16, i16 } %q0, i16 %r, 1
  ret { i16, i16 } %qr
}
