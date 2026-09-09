; Regression test for an IA-16 (pre-386) miscompile triggered by the
; interaction between the MOVZX16rr8_PSEUDO expansion and
; MachineCopyPropagation (MCP).
;
; The pseudo expands as
;
;     $ah = MOV8ri 0                       ; zero AH
;     $al = COPY $src, implicit-def $ax    ; partial AL write; LiveVariables
;                                          ; attaches implicit-def $ax to the
;                                          ; *last* partial def to mark AX live
;     %dst = COPY $ax                      ; lift AX out into a virtual reg
;
; Previously the expansion wrote AL FIRST and AH last. LiveVariables
; therefore attached `implicit-def $ax` to `$ah = MOV8ri 0`. MCP then
; saw an instruction that explicitly defined AH and implicitly defined
; AX, treated it as a full clobber of AX, dropped its tracker entry for
; the prior `$al = COPY $src` and — because nothing matched the
; successor's `$ax` livein — deleted that COPY as dead. The byte value
; was silently lost: AX ended up as `zext(<whatever AL held earlier>)`
; (typically the byte value before the zext, e.g. the raw 'type' field
; in an MCB).
;
; In the IR below this manifests as `select (cmp_eq %t,77) | (cmp_eq
; %t,90), 0, 4`, which lowers to `(boolean << 2)`. With the bug the
; shift operates on the raw byte and the function returns
; `byte<<2`, producing 0x168 (360) for the input value 90 instead of
; the expected 0. ChickenDOS's mem_core_read_block ran into this for
; `'Z'` (0x5A) MCBs and lost the free-block tail of the chain.
;
; The boolean may be allocated directly in AL, eliminating the byte COPY.
; Check that AL receives the comparison result, AH is cleared, and the shift
; uses that boolean rather than the original input. The shift count must use
; CL on the 8086, which cannot encode an immediate multi-bit shift.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s

define i16 @classify(i8 noundef zeroext %0) {
  %2 = icmp eq i8 %0, 77
  %3 = icmp eq i8 %0, 90
  %4 = or i1 %2, %3
  %5 = select i1 %4, i16 0, i16 4
  ret i16 %5
}

; CHECK-LABEL: classify:
; CHECK: movb 4(%bp), %al
; CHECK-NEXT: movb $0, %ah
; CHECK-NEXT: movw %ax, %dx
; CHECK-NEXT: cmpw $90, %ax
; CHECK-NEXT: movb $1, %al
; CHECK-NEXT: jne [[BOOL_END:.LBB[0-9_]+]]
; CHECK: movb $0, %al
; CHECK-NEXT: [[BOOL_END]]:
; CHECK-NEXT: movb $0, %ah
; CHECK: movb $2, %cl
; CHECK-NEXT: shlw %cl, %ax
; CHECK-NEXT: cmpw $77, %dx
; CHECK-NEXT: movw $0, %cx
; CHECK-NEXT: je [[END:.LBB[0-9_]+]]
; CHECK: movw %ax, %cx
; CHECK-NEXT: [[END]]:
; CHECK-NEXT: movw %cx, %ax
; CHECK: retw
