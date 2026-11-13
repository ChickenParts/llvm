; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -filetype=obj < %s -o %t
; RUN: llvm-readobj --unwind %t | FileCheck %s
; CHECK: DW_CFA_def_cfa_register: reg14
; CHECK: DW_CFA_remember_state
; CHECK: DW_CFA_def_cfa: reg15 +4
; CHECK: DW_CFA_restore: reg14
; CHECK: DW_CFA_restore_state
; CHECK: DW_CFA_remember_state
; CHECK: DW_CFA_def_cfa: reg15 +4
; CHECK: DW_CFA_restore: reg14

define i32 @returns(i32 %x) uwtable "frame-pointer"="all" {
entry:
  %c = icmp eq i32 %x, 0
  br i1 %c, label %first, label %second
first:
  call void asm sideeffect "nop", ""()
  ret i32 1
second:
  call void asm sideeffect "nop; nop", ""()
  ret i32 2
}
