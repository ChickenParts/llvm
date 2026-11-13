; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -filetype=obj < %s -o %t
; RUN: llvm-readobj --unwind %t | FileCheck %s
; RUN: llc -mtriple=m68k-apple-nextstep -mcpu=M68040 < %s | FileCheck %s --check-prefix=NEXT
; CHECK: return_address_register: 24
; CHECK: DW_CFA_def_cfa: reg15 +4
; CHECK: DW_CFA_offset: reg24 -4
; CHECK: DW_CFA_def_cfa_offset: +8
; CHECK: DW_CFA_offset: reg14 -8
; CHECK: DW_CFA_def_cfa_register: reg14
; CHECK: DW_CFA_def_cfa: reg15 +4
; CHECK: DW_CFA_restore: reg14
; CHECK: DW_CFA_def_cfa_offset: +36
; CHECK: DW_CFA_def_cfa_offset: +4
; NEXT: link.w %a6, #0
; NEXT: .cfi_def_cfa_offset 8
; NEXT: .cfi_offset %a6, -8
; NEXT: .cfi_def_cfa_register %a6

define i32 @with_frame(i32 %x) uwtable "frame-pointer"="all" {
  %y = add i32 %x, 1
  ret i32 %y
}

define i32 @stack_frame(i32 %x) uwtable {
  %p = alloca [8 x i32], align 4
  store volatile i32 %x, ptr %p, align 4
  %v = load volatile i32, ptr %p, align 4
  ret i32 %v
}
