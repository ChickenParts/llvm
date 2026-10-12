; RUN: llc < %s -mtriple=m68k -mcpu=M68000 -verify-machineinstrs | FileCheck %s --check-prefix=M68000
; RUN: llc < %s -mtriple=m68k -mcpu=M68020 -verify-machineinstrs | FileCheck %s --check-prefix=M68020

define i32 @smul_overflow_branch(i32 %a, i32 %b) nounwind {
; M68000-LABEL: smul_overflow_branch:
; M68000-NOT: muls.l
; M68000-NOT: mulu.l
; M68000: rts
; M68020-LABEL: smul_overflow_branch:
; M68020: muls.l
entry:
  %result = call { i32, i1 } @llvm.smul.with.overflow.i32(i32 %a, i32 %b)
  %product = extractvalue { i32, i1 } %result, 0
  %overflow = extractvalue { i32, i1 } %result, 1
  br i1 %overflow, label %overflow.path, label %valid

overflow.path:
  ret i32 -1

valid:
  ret i32 %product
}

declare { i32, i1 } @llvm.smul.with.overflow.i32(i32, i32)
