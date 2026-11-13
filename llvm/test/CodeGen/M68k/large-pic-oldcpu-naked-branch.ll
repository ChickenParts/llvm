; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o /dev/null 2>&1 | FileCheck %s
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68010 -relocation-model=pic -code-model=large -filetype=obj < %s -o /dev/null 2>&1 | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large < %s | not llvm-mc -triple=m68k-linux-gnu -mcpu=M68000 -filetype=obj -o /dev/null 2>&1 | FileCheck %s
; CHECK: PC-relative displacement out of range
;
; A naked function has no ABI stack guarantee, so do not insert the veneer.
@flag = external global i32
define i32 @naked_branch() naked {
entry:
  %x = load volatile i32, ptr @flag
  %c = icmp eq i32 %x, 0
  br i1 %c, label %far, label %near
near:
  call void asm sideeffect ".space 40000", ""()
  ret i32 1
far:
  ret i32 2
}
