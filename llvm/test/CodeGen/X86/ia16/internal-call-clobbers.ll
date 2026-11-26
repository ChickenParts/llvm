; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefix=DEFAULT
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -x86-ia16-internal-call-conv -verify-machineinstrs < %s | FileCheck %s --check-prefix=PRIVATE
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -x86-ia16-internal-call-conv -verify-machineinstrs < %s | FileCheck %s --check-prefixes=FAR,WAT

; BX is the third fastcc argument. With the existing fastcc mask it survives a
; two-argument call, but a proved private call makes BX caller-saved and forces
; the caller to preserve the live value. The tail hint must remain a CALL while
; this value is live across it.
define internal fastcc i16 @private_pair(i16 %a, i16 %b) {
  %sum = add i16 %a, %b
  ret i16 %sum
}

; PRIVATE-LABEL: private_pair:
; PRIVATE-NOT:   pushw %bx
; PRIVATE-NOT:   pushw %cx
; PRIVATE:       retw

define fastcc i16 @live_bx_across_private_pair(i16 %a, i16 %b, i16 %keep) {
; DEFAULT-LABEL: live_bx_across_private_pair:
; DEFAULT-NOT:   pushw %bx
; DEFAULT:       callw private_pair
; DEFAULT-NOT:   popw %bx
; DEFAULT:       addw %bx, %ax
; PRIVATE-LABEL: live_bx_across_private_pair:
; PRIVATE:       movw %bx, %si
; PRIVATE:       callw private_pair
; PRIVATE:       addw %si, %ax
  %sum = tail call fastcc i16 @private_pair(i16 %a, i16 %b)
  %result = add i16 %sum, %keep
  ret i16 %result
}

; A true tail-position forwarding function has the same FastCC ID as its
; marked callee, but keeps the old caller contract. IA-16 currently lowers it
; as a normal call; the callee clobbers BX/CX, which this function must restore.
define fastcc i16 @tail_forward(i16 %a, i16 %b) {
; PRIVATE-LABEL: tail_forward:
; PRIVATE:       pushw %bx
; PRIVATE:       pushw %cx
; PRIVATE:       callw private_pair
; PRIVATE:       popw %cx
; PRIVATE:       popw %bx
; PRIVATE:       retw
  %result = tail call fastcc i16 @private_pair(i16 %a, i16 %b)
  ret i16 %result
}

; An externally visible FastCC definition does not qualify. Its unused BX
; argument remains preserved across calls under the established contract.
define fastcc i16 @external_pair(i16 %a, i16 %b) {
  %sum = add i16 %a, %b
  ret i16 %sum
}

define fastcc i16 @call_external_pair(i16 %a, i16 %b, i16 %keep) {
; PRIVATE-LABEL: call_external_pair:
; PRIVATE-NOT:   pushw %bx
; PRIVATE:       callw external_pair
; PRIVATE-NOT:   popw %bx
; PRIVATE:       addw %bx, %ax
  %sum = call fastcc i16 @external_pair(i16 %a, i16 %b)
  %result = add i16 %sum, %keep
  ret i16 %result
}

; Under the large memory model, the i64 argument occupies AX:DX:BX:CX. The far
; data pointer and trailing scalar then form the stack-passed suffix, which the
; callee removes. The private call contract must not change that ABI layout.
define internal fastcc i64 @private_wide(i64 %value, ptr %far, i16 %suffix) {
; FAR-LABEL: private_wide:
; FAR:         6(%bp)
; FAR:         10(%bp)
; FAR:         lretw $6
  %pointed = load i16, ptr %far, align 2
  %pointed.wide = zext i16 %pointed to i64
  %suffix.wide = zext i16 %suffix to i64
  %with.pointed = add i64 %value, %pointed.wide
  %result = add i64 %with.pointed, %suffix.wide
  ret i64 %result
}

define i64 @call_private_wide(i64 %value, ptr %far, i16 %suffix) {
; FAR-LABEL: call_private_wide:
; FAR:         lcallw {{.*}}private_wide
; FAR-NOT:     addw $6, %sp
  %result = call fastcc i64 @private_wide(i64 %value, ptr %far,
                                          i16 %suffix)
  ret i64 %result
}

; WatCall has a distinct DX:CX:BX:AX i64 return mapping. The private clobber
; marker must leave that result mapping and the same far stack suffix intact.
define internal x86_watcallcc i64 @private_watwide(i64 %value, ptr %far,
                                                   i16 %suffix) {
; WAT-LABEL: private_watwide:
; WAT:         lesw 6(%bp), %si
; WAT:         addw %si, %dx
; WAT:         adcw $0, %cx
; WAT:         adcw $0, %bx
; WAT:         adcw $0, %ax
; WAT:         addw 10(%bp), %dx
; WAT:         lretw $6
  %pointed = load i16, ptr %far, align 2
  %pointed.wide = zext i16 %pointed to i64
  %suffix.wide = zext i16 %suffix to i64
  %with.pointed = add i64 %value, %pointed.wide
  %result = add i64 %with.pointed, %suffix.wide
  ret i64 %result
}

define x86_watcallcc i64 @call_private_watwide(i64 %value, ptr %far,
                                               i16 %suffix) {
; WAT-LABEL: call_private_watwide:
; WAT:         lcallw {{.*}}private_watwide
; WAT-NOT:     addw $6, %sp
  %result = call x86_watcallcc i64 @private_watwide(i64 %value, ptr %far,
                                                     i16 %suffix)
  ret i64 %result
}
