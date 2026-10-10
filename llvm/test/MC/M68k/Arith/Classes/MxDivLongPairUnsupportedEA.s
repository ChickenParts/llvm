; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s

; Address-register direct is not a legal DIVS long source EA.
divsl.l %a0, %d0:%d1
; An absolute address without an explicit width stays ambiguous and must not
; silently select absolute short and truncate its high word.
divsl.l 0x12345678, %d0:%d1
; Explicit widths must reject values that do not fit their extension fields.
divsl.l 0x12345678:w, %d0:%d1
divsl.l 0x100000000:l, %d0:%d1
; PC-relative displacements and brief indexes also reject out-of-range values.
divsl.l 32768(%pc), %d0:%d1
divsl.l (128,%pc,%d2.w), %d0:%d1

; CHECK-COUNT-6: error:
