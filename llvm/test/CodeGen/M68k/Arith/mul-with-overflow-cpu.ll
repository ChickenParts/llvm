; RUN: llc < %s -mtriple=m68k -mcpu=M68000 -verify-machineinstrs | FileCheck %s --check-prefix=M68000
; RUN: llc < %s -mtriple=m68k -mcpu=M68000 -verify-machineinstrs -filetype=obj -o %t.o
; RUN: llc < %s -mtriple=m68k -mcpu=M68020 -verify-machineinstrs | FileCheck %s --check-prefix=M68020

define i32 @smul_overflow(i32 %a, i32 %b) nounwind {
; M68000-LABEL: smul_overflow:
; M68000-NOT: muls.l
; M68000-NOT: mulu.l
; M68000-LABEL: umul_overflow:
; M68000-NOT: muls.l
; M68000-NOT: mulu.l
; M68000: rts
; M68020-LABEL: smul_overflow:
; M68020: muls.l
entry:
  %result = call { i32, i1 } @llvm.smul.with.overflow.i32(i32 %a, i32 %b)
  %product = extractvalue { i32, i1 } %result, 0
  %overflow = extractvalue { i32, i1 } %result, 1
  %selected = select i1 %overflow, i32 -1, i32 %product
  ret i32 %selected
}

define i32 @umul_overflow(i32 %a, i32 %b) nounwind {
; M68020-LABEL: umul_overflow:
; M68020: mulu.l
entry:
  %result = call { i32, i1 } @llvm.umul.with.overflow.i32(i32 %a, i32 %b)
  %product = extractvalue { i32, i1 } %result, 0
  %overflow = extractvalue { i32, i1 } %result, 1
  %selected = select i1 %overflow, i32 -1, i32 %product
  ret i32 %selected
}

declare { i32, i1 } @llvm.smul.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.umul.with.overflow.i32(i32, i32)
