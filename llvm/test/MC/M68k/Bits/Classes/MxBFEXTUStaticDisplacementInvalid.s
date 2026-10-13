; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s 2>&1 | FileCheck %s

; Static bit-field selectors and d16(An) displacements must remain in their
; architectural ranges; this feature does not widen to dynamic-displaced or
; undisplaced static operands.
; CHECK-COUNT-12: error:
bfextu 0(%a0){-1:1}, %d0
bfextu 0(%a0){32:1}, %d0
bfextu 0(%a0){0:0}, %d0
bfextu 0(%a0){0:33}, %d0
bfextu 32768(%a0){0:1}, %d0
bfextu -32769(%a0){0:1}, %d0
bfextu 4(%a0){%d0:%d1}, %d0
bfextu (%a0){1:1}, %d0
bfextu 4(%pc){1:1}, %d0
bfextu 0(%a0){0xffffffffffffffff:1}, %d0
bfextu 0(%a0){-0xffffffffffffffff:1}, %d0
bfextu 0(%a0){-0x8000000000000000:1}, %d0
