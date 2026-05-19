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
; The CHECKs below pin down the post-fix expansion (zero AH first, then
; the AL write last) and the presence of `movb %{{[a-z]+}}, %al` —
; i.e. that MCP did NOT delete the boolean-to-AL copy.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s

define i16 @classify(i8 noundef zeroext %0) {
  %2 = icmp eq i8 %0, 77
  %3 = icmp eq i8 %0, 90
  %4 = or i1 %2, %3
  %5 = select i1 %4, i16 0, i16 4
  ret i16 %5
}

; CHECK-LABEL: classify:
; AH must be zeroed explicitly. MCP must NOT delete the COPY that
; writes the boolean into AL; the SHL that produces 0 or 4 must operate
; on AX-as-zext(boolean), not AX-as-zext(byte).
;
; CHECK:        movb    $0, %ah
; CHECK:        movb    %{{[a-z]+}}, %al
; CHECK:        shlw    $2, %ax
