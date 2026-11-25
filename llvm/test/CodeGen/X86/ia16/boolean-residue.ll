; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

; The carry-derived result is already 0 or 1 in AX. Re-extending the i8
; boolean must not add an AND mask after the word result is formed.
define i16 @boolean_from_byte(i8 %failed) minsize optsize {
entry:
  %ok = icmp eq i8 %failed, 0
  %ret = zext i1 %ok to i16
  ret i16 %ret
}

; CHECK-LABEL: boolean_from_byte:
; CHECK:       sbbw %ax, %ax
; CHECK-NEXT:  incw %ax
; CHECK-NOT:   andw $255, %ax
; CHECK:       retw
