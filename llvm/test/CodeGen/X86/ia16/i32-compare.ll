; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; i32 equality — expanded via XOR+OR into i16 operations
define i16 @cmp_eq(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_eq:
; CHECK: xorw
; CHECK: xorw
; CHECK: orw
; CHECK: sete %al
; CHECK: retw
  %r = icmp eq i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 inequality — expanded via XOR+OR into i16 operations
define i16 @cmp_ne(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_ne:
; CHECK: xorw
; CHECK: xorw
; CHECK: orw
; CHECK: setne %al
; CHECK: retw
  %r = icmp ne i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 signed less-than — expanded via CMP+SBB (SETCCCARRY)
define i16 @cmp_slt(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_slt:
; CHECK: sbbw
; CHECK: setl %al
; CHECK: retw
  %r = icmp slt i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 unsigned less-than — expanded via CMP+SBB (SETCCCARRY)
define i16 @cmp_ult(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_ult:
; CHECK: sbbw
; CHECK: setb %al
; CHECK: retw
  %r = icmp ult i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

attributes #0 = { nounwind }
