; Verify that i8→i16 zero-extending loads on IA-16 (pre-386) emit an
; explicit `mov ah, 0` to clear the high half of AX after the byte
; load. The previous expansion of MOVZX16rm8_PSEUDO used `MOV16ri 0`
; + `INSERT_SUBREG sub_8bit`, which the register coalescer eliminated
; because it incorrectly treated the byte load as fully redefining the
; parent 16-bit register. The miscompile produced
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
; The load of the byte goes into AL, then AH is zeroed *explicitly*
; (a fixed-physreg `mov ah, $0`) before any 16-bit operation reads AX.
; CHECK: movb	g_state, %al
; CHECK-NEXT: movb	$0, %ah
; Both CMP and a dead-result SUB set the equality flags from zero-extended AX.
; CHECK: {{cmpw|subw}}	$1, %ax
