; A byte load compared as an i16 must not read stale AH. The compare may fold
; to a direct byte memory compare; if the load is widened, AH must be cleared
; before an operation reads AX. The previous expansion of MOVZX16rm8_PSEUDO
; used `MOV16ri 0` + `INSERT_SUBREG sub_8bit`, which the register coalescer
; eliminated because it incorrectly treated the byte load as fully redefining
; the parent 16-bit register. The miscompile produced
;
;     mov al, [g_state]   ; AL = byte, AH = caller-leftover
;     cmp ax, 1           ; reads stale AH
;
; which broke ChickenDOS's `g_state.initialized != 1` check and looked
; like the C runtime ignored mem_init.

; RUN: llc -mtriple=ia16-pc-msdos -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=generic -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

@g_state = dso_local local_unnamed_addr global i8 0

define i16 @check() {
  %v = load i8, ptr @g_state, align 1
  %z = zext i8 %v to i16
  %r = icmp eq i16 %z, 1
  %ret = select i1 %r, i16 0, i16 2
  ret i16 %ret
}

; CHECK-LABEL: check:
; A folded byte compare avoids AX until the boolean is materialized. For an
; explicit zero extension, require AH to be cleared before a word operation.
; CHECK: {{(cmpb[ \t]+\$1, g_state|movb[ \t]+g_state, %al)}}
; CHECK-NOT: {{(cmpw|subw)}}.*%ax
; CHECK: movb	$0, %ah
; CHECK: addw	%ax, %ax
