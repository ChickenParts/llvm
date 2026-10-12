; RUN: llc < %s -mtriple=m68k -mcpu=M68000 -verify-machineinstrs | FileCheck %s --check-prefix=M68000
; RUN: llc < %s -mtriple=m68k -mcpu=M68000 -verify-machineinstrs -filetype=obj -o %t.m68000.o
; RUN: llc < %s -mtriple=m68k -mcpu=M68020 -verify-machineinstrs | FileCheck %s --check-prefix=M68020
; RUN: llc < %s -mtriple=m68k -mcpu=M68020 -verify-machineinstrs -filetype=obj -o %t.m68020.o

; Each flag-only function must calculate overflow from its runtime operands.
; The multiply result is also consumed by the select and branch cases below.
define i1 @smulo_i8_flag(i8 %a, i8 %b) {
; M68000-LABEL: smulo_i8_flag:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: sne
; M68000: rts
; M68020-LABEL: smulo_i8_flag:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: sne
; M68020: rts
  %r = call { i8, i1 } @llvm.smul.with.overflow.i8(i8 %a, i8 %b)
  %overflow = extractvalue { i8, i1 } %r, 1
  ret i1 %overflow
}

define i1 @umulo_i8_flag(i8 %a, i8 %b) {
; M68000-LABEL: umulo_i8_flag:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: sne
; M68000: rts
; M68020-LABEL: umulo_i8_flag:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: sne
; M68020: rts
  %r = call { i8, i1 } @llvm.umul.with.overflow.i8(i8 %a, i8 %b)
  %overflow = extractvalue { i8, i1 } %r, 1
  ret i1 %overflow
}

define i1 @smulo_i16_flag(i16 %a, i16 %b) {
; M68000-LABEL: smulo_i16_flag:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: sne
; M68000: rts
; M68020-LABEL: smulo_i16_flag:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: sne
; M68020: rts
  %r = call { i16, i1 } @llvm.smul.with.overflow.i16(i16 %a, i16 %b)
  %overflow = extractvalue { i16, i1 } %r, 1
  ret i1 %overflow
}

define i1 @umulo_i16_flag(i16 %a, i16 %b) {
; M68000-LABEL: umulo_i16_flag:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: sne
; M68000: rts
; M68020-LABEL: umulo_i16_flag:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: sne
; M68020: rts
  %r = call { i16, i1 } @llvm.umul.with.overflow.i16(i16 %a, i16 %b)
  %overflow = extractvalue { i16, i1 } %r, 1
  ret i1 %overflow
}

; Selects must still depend on the overflow result and retain the low product.
define i8 @smulo_i8_select(i8 %a, i8 %b) {
; M68000-LABEL: smulo_i8_select:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
; M68020-LABEL: smulo_i8_select:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
  %r = call { i8, i1 } @llvm.smul.with.overflow.i8(i8 %a, i8 %b)
  %product = extractvalue { i8, i1 } %r, 0
  %overflow = extractvalue { i8, i1 } %r, 1
  %selected = select i1 %overflow, i8 -1, i8 %product
  ret i8 %selected
}

define i8 @umulo_i8_select(i8 %a, i8 %b) {
; M68000-LABEL: umulo_i8_select:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
; M68020-LABEL: umulo_i8_select:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
  %r = call { i8, i1 } @llvm.umul.with.overflow.i8(i8 %a, i8 %b)
  %product = extractvalue { i8, i1 } %r, 0
  %overflow = extractvalue { i8, i1 } %r, 1
  %selected = select i1 %overflow, i8 -1, i8 %product
  ret i8 %selected
}

define i16 @smulo_i16_select(i16 %a, i16 %b) {
; M68000-LABEL: smulo_i16_select:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
; M68020-LABEL: smulo_i16_select:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
  %r = call { i16, i1 } @llvm.smul.with.overflow.i16(i16 %a, i16 %b)
  %product = extractvalue { i16, i1 } %r, 0
  %overflow = extractvalue { i16, i1 } %r, 1
  %selected = select i1 %overflow, i16 -1, i16 %product
  ret i16 %selected
}

define i16 @umulo_i16_select(i16 %a, i16 %b) {
; M68000-LABEL: umulo_i16_select:
; M68000: mul
; M68000: {{(cmp|tst)}}
; M68000: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
; M68020-LABEL: umulo_i16_select:
; M68020: mul
; M68020: {{(cmp|tst)}}
; M68020: {{(b|s)(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}}
  %r = call { i16, i1 } @llvm.umul.with.overflow.i16(i16 %a, i16 %b)
  %product = extractvalue { i16, i1 } %r, 0
  %overflow = extractvalue { i16, i1 } %r, 1
  %selected = select i1 %overflow, i16 -1, i16 %product
  ret i16 %selected
}

; Branches on the computed predicate must not be folded to the valid path.
define i8 @smulo_i8_branch(i8 %a, i8 %b) {
; M68000-LABEL: smulo_i8_branch:
; M68000: mul
; M68000: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
; M68020-LABEL: smulo_i8_branch:
; M68020: mul
; M68020: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
  %r = call { i8, i1 } @llvm.smul.with.overflow.i8(i8 %a, i8 %b)
  %product = extractvalue { i8, i1 } %r, 0
  %overflow = extractvalue { i8, i1 } %r, 1
  br i1 %overflow, label %overflow.path, label %valid
overflow.path:
  ret i8 -1
valid:
  ret i8 %product
}

define i8 @umulo_i8_branch(i8 %a, i8 %b) {
; M68000-LABEL: umulo_i8_branch:
; M68000: mul
; M68000: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
; M68020-LABEL: umulo_i8_branch:
; M68020: mul
; M68020: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
  %r = call { i8, i1 } @llvm.umul.with.overflow.i8(i8 %a, i8 %b)
  %product = extractvalue { i8, i1 } %r, 0
  %overflow = extractvalue { i8, i1 } %r, 1
  br i1 %overflow, label %overflow.path, label %valid
overflow.path:
  ret i8 -1
valid:
  ret i8 %product
}

define i16 @smulo_i16_branch(i16 %a, i16 %b) {
; M68000-LABEL: smulo_i16_branch:
; M68000: mul
; M68000: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
; M68020-LABEL: smulo_i16_branch:
; M68020: mul
; M68020: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
  %r = call { i16, i1 } @llvm.smul.with.overflow.i16(i16 %a, i16 %b)
  %product = extractvalue { i16, i1 } %r, 0
  %overflow = extractvalue { i16, i1 } %r, 1
  br i1 %overflow, label %overflow.path, label %valid
overflow.path:
  ret i16 -1
valid:
  ret i16 %product
}

define i16 @umulo_i16_branch(i16 %a, i16 %b) {
; M68000-LABEL: umulo_i16_branch:
; M68000: mul
; M68000: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
; M68020-LABEL: umulo_i16_branch:
; M68020: mul
; M68020: b{{(vs|vc|cc|cs|eq|ne|ge|gt|le|lt|hi|ls|mi|pl)}} .LBB
  %r = call { i16, i1 } @llvm.umul.with.overflow.i16(i16 %a, i16 %b)
  %product = extractvalue { i16, i1 } %r, 0
  %overflow = extractvalue { i16, i1 } %r, 1
  br i1 %overflow, label %overflow.path, label %valid
overflow.path:
  ret i16 -1
valid:
  ret i16 %product
}

declare { i8, i1 } @llvm.smul.with.overflow.i8(i8, i8)
declare { i8, i1 } @llvm.umul.with.overflow.i8(i8, i8)
declare { i16, i1 } @llvm.smul.with.overflow.i16(i16, i16)
declare { i16, i1 } @llvm.umul.with.overflow.i16(i16, i16)
