; IA-16 has no SIB byte, so the X86 codegen's preferred jump-table
; dispatch `jmpw *table(%si,%si)` is unencodable in 16-bit ModRM and
; gets silently mis-encoded as `*table(%bp)` with the index dropped —
; corrupting the switch result at runtime.
;
; Regression test: a switch with enough cases to normally trigger a
; jump table must instead lower to a compare/branch tree on ia16.
; We check that no JT label, no JT_PIC opcode (jmpw *...), and no
; switch-lookup-table data symbol is emitted.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s

define i16 @map(i16 %status) {
entry:
  switch i16 %status, label %sw.default [
    i16 0, label %sw.bb0
    i16 1, label %sw.bb1
    i16 2, label %sw.bb2
    i16 3, label %sw.bb3
    i16 4, label %sw.bb4
    i16 5, label %sw.bb5
    i16 6, label %sw.bb6
    i16 7, label %sw.bb7
    i16 8, label %sw.bb8
  ]
sw.bb0: ret i16 0
sw.bb1: ret i16 163
sw.bb2: ret i16 162
sw.bb3: ret i16 160
sw.bb4: ret i16 171
sw.bb5: ret i16 170
sw.bb6: ret i16 145
sw.bb7: ret i16 147
sw.bb8: ret i16 130
sw.default: ret i16 128
}

; CHECK-LABEL: map:

; The lowered code must use cmp/branch — at least one cmpw $immediate.
; CHECK: cmpw	$

; The lowered code must NOT contain the broken indirect jump-through-table
; form, the jump-table label, or a value-lookup data symbol.
; CHECK-NOT: jmpw	*
; CHECK-NOT: LJTI
; CHECK-NOT: switch.table
