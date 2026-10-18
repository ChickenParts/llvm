; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s 2>&1 \
; RUN:   | FileCheck %s --check-prefix=CHECK

; Static Dn sources require a data register, literal selectors, offset 0..31,
; and width 1..32. Do not accept mixed selectors or incomplete syntax.
; CHECK-COUNT-15: error:
bfextu %d2{-1:1}, %d1
bfextu %d2{32:1}, %d1
bfextu %d2{0:0}, %d1
bfextu %d2{0:33}, %d1
bfextu %a2{0:3}, %d1
bfextu %d2{%d0:3}, %d1
bfextu %d2{0:%d1}, %d1
bfextu %d2{0 3}, %d1
bfextu %d2{0:3, %d1
bfextu 74(%pc){0:4}, %d0
bfextu sp@(32768){#0:#1},d0
bfextu sp@(-32769){#0:#1},d0
bfextu sp@(32767 +1){#0:#1},d0
bfextu sp@(static_bitfield_symbol){#0:#1},d0
bfextu sp@(74){#0:#4},a0
