; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s
; RUN: llvm-readobj --unwind %t 2>/dev/null | FileCheck %s --check-prefix=FRAME
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large < %s | llvm-mc -triple=m68k-linux-gnu -mcpu=M68000 -filetype=obj -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s
; RUN: llvm-readobj --unwind %t 2>/dev/null | FileCheck %s --check-prefix=FRAME
; RUN: llc -no-integrated-as -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large < %s | llvm-mc -triple=m68k-linux-gnu -mcpu=M68000 -filetype=obj -o %t
; RUN: llvm-readobj --unwind %t 2>/dev/null | FileCheck %s --check-prefix=FRAME
; CHECK-LABEL: <inline_before_branch>:
; CHECK: subq.l #4, %sp
; CHECK: movem.l %a0, -(%sp)
; CHECK: rts

define i32 @inline_before_branch(i32 %x) uwtable {
entry:
  call void asm sideeffect "", ""()
  call void asm sideeffect "nop", ""()
  %c = icmp eq i32 %x, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 40000", ""()
  ret i32 1
far:
  ret i32 2
}

; A raw directive changes the surrounding CFA, but does not change A6.
; The veneer needs its own A6 rule and must restore the preceding rule.
; CHECK-LABEL: <inline_cfi_before_branch>:
; CHECK: subq.l #4, %sp
; CHECK: movem.l %a0, -(%sp)
; CHECK: rts

define i32 @inline_cfi_before_branch(i32 %x) uwtable {
entry:
  call void asm sideeffect ".cfi_def_cfa %sp, 4", ""()
  %c = icmp eq i32 %x, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 40000", ""()
  ret i32 1
far:
  ret i32 2
}
; FRAME: FDE length=
; FRAME: DW_CFA_remember_state:
; FRAME-NEXT: DW_CFA_def_cfa: reg14 +8
; FRAME-NEXT: DW_CFA_advance_loc: 30
; FRAME-NEXT: DW_CFA_restore_state:
; FRAME: FDE length=
; FRAME: DW_CFA_def_cfa: reg15 +4
; FRAME: DW_CFA_remember_state:
; FRAME-NEXT: DW_CFA_def_cfa: reg14 +8
; FRAME-NEXT: DW_CFA_advance_loc: 30
; FRAME-NEXT: DW_CFA_restore_state:

; CHECK-LABEL: <inline_multiple_returns>:
; CHECK: subq.l #4, %sp
; CHECK: movem.l %a0, -(%sp)

define i32 @inline_multiple_returns(i32 %x, i32 %y) uwtable {
entry:
  call void asm sideeffect "nop", ""()
  %early = icmp eq i32 %x, 0
  br i1 %early, label %ret0, label %test
ret0:
  ret i32 0
test:
  %c = icmp eq i32 %y, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 40000", ""()
  ret i32 1
far:
  ret i32 2
}
