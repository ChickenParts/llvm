; 16-bit X86 ModRM has no SIB byte; only the four pairs (BX|BP)+(SI|DI)
; are valid base+index forms.  At SDISel time, GR16_ADDR (the BaseReg
; class) includes SI/DI too, so the register allocator can hand back
; unencodable [SI+DI] or [BX+BP] pairs that the encoder must hard-fail
; on.
;
; A loop like
;     for (i = 0; i < n; i++) g_store[dst+i] = g_store[src+i];
; produced exactly that miscompile pre-fix: the X86 SDISel folded the
; `(add dst, i)` and `(add src, i)` adds into the address-mode
; base+index slots, RA assigned dst→SI and src→BX (one valid, one not),
; and the store side emitted `g_store(%si,%di)` — which the encoder
; then hard-failed on with our 16-bit ModRM safety check.
;
; Fix decomposes any base+index pair on 16-bit into `(add base, index)`
; → BaseReg, leaving IndexReg null; the load uses `[singlereg+disp]`,
; always encodable.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s

@g_store = local_unnamed_addr global [256 x i8] zeroinitializer

define void @copy(i16 %dst, i16 %src, i16 %n) {
entry:
  %cmp = icmp eq i16 %n, 0
  br i1 %cmp, label %exit, label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %i.next, %loop ]
  %src.idx = add i16 %i, %src
  %src.gep = getelementptr [256 x i8], ptr @g_store, i16 0, i16 %src.idx
  %v = load i8, ptr %src.gep, align 1
  %dst.idx = add i16 %i, %dst
  %dst.gep = getelementptr [256 x i8], ptr @g_store, i16 0, i16 %dst.idx
  store i8 %v, ptr %dst.gep, align 1
  %i.next = add i16 %i, 1
  %done = icmp eq i16 %i.next, %n
  br i1 %done, label %exit, label %loop

exit:
  ret void
}

; CHECK-LABEL: copy:
; The address must be computed as a single-register base — never
; `g_store(%reg,%reg)` with two registers, since the regalloc cannot
; guarantee a valid (BX|BP)+(SI|DI) pair.
; CHECK-NOT: g_store(%{{[a-z]+}},%{{[a-z]+}})
; And we must produce the explicit ADDs that decompose base+index.
; CHECK: addw	%si
