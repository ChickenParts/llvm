; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu -filetype=obj < %s -o %t
; RUN: llvm-readobj --unwind %t | FileCheck %s
; RUN: llc -mtriple=m68k-apple-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_def_cfa_offset: +20
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_offset: reg2 -8
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_offset: reg18 -20
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_restore: reg2
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_restore: reg18
; CHECK: DW_CFA_advance_loc: 6
; CHECK: DW_CFA_def_cfa_offset: +4
; CHECK: DW_CFA_offset: reg2 -16
; CHECK: DW_CFA_offset: reg3 -12
; CHECK: DW_CFA_offset: reg12 -8
; NEXT: movem.l %d2
; NEXT-NEXT: .cfi_offset %d2, -8
; NEXT-NEXT: fmove.x %fp2
; NEXT-NEXT: .cfi_offset %fp2, -20

define void @callee_saves() uwtable {
  call void asm sideeffect "", "~{d2},~{fp2}"()
  ret void
}

define void @multiple_saves() uwtable {
  call void asm sideeffect "", "~{d2},~{d3},~{a4}"()
  ret void
}
