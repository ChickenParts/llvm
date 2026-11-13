; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefix=OBJ
; RUN: llvm-readobj --unwind %t 2>/dev/null | FileCheck %s --check-prefix=FRAME
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large < %s | FileCheck %s --check-prefix=CFI
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefix=NEAR
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68010 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefix=OBJ
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large < %s | llvm-mc -triple=m68k-linux-gnu -mcpu=M68000 -filetype=obj -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefix=OBJ
;
; The far branch must preserve CCR, A0 and SP and must not need a text reloc.
; OBJ-LABEL: <far_branch>:
; OBJ: {{bne|beq}}
; OBJ: subq.l #4, %sp
; OBJ: movem.l %a0, -(%sp)
; OBJ: lea (0,%pc), %a0
; OBJ: adda.l #{{[0-9]+}}, %a0
; OBJ: movem.l %a0, (4,%sp)
; OBJ: movem.l (%sp)+, %a0
; OBJ: rts
; OBJ-NOT: R_68K_32
; NEAR-LABEL: <near_branch>:
; NEAR: 67 00 00 88
; NEAR-NOT: subq.l #4, %sp
; NEAR: rts
; CFI-LABEL: far_branch:
; CFI: link.w %a6
; CFI: .cfi_def_cfa_register %a6
; CFI: subq.l #4, %sp
; The first FDE switches to A6 before the veneer and stays there until the
; first epilogue, after the full 40000-byte branch span.
; FRAME: DW_CFA_def_cfa: reg15 +4
; FRAME: DW_CFA_offset: reg24 -4
; FRAME: DW_CFA_def_cfa_register: reg14
; FRAME-NEXT: DW_CFA_advance_loc2: 40040
; FRAME-NEXT: DW_CFA_remember_state

define i32 @far_branch(i32 %x) {
entry:
  %c = icmp eq i32 %x, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 40000", ""()
  ret i32 1
far:
  ret i32 2
}

; A branch within the signed word range remains a compact word branch in
; object output, despite being marked as eligible for the far veneer.
define i32 @near_branch(i32 %x) {
entry:
  %c = icmp eq i32 %x, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 128", ""()
  ret i32 1
far:
  ret i32 2
}
