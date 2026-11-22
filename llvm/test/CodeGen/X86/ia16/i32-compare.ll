; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s

; i32 equality — expanded via XOR+OR, then normalized to an exact 0/1 result.
define i16 @cmp_eq(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_eq:
; CHECK: xorw
; CHECK: xorw
; CHECK: orw
; CHECK: negw %ax
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: incw %ax
; CHECK-NOT: je
; CHECK: retw
  %r = icmp eq i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 inequality — combine the two word compares, then materialize the boolean
; from carry: CF is set only for zero, so SBB followed by INC gives 1 for != 0.
define i16 @cmp_ne(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_ne:
; CHECK: xorw
; CHECK: xorw
; CHECK: orw
; CHECK: cmpw $1,
; CHECK: sbbw %ax, %ax
; CHECK-NEXT: incw %ax
; CHECK-NOT: jne
; CHECK: retw
  %r = icmp ne i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 signed less-than — expanded via CMP+SBB then branch-based setcc
define i16 @cmp_slt(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_slt:
; CHECK: sbbw
; CHECK: jl
; CHECK: retw
  %r = icmp slt i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

; i32 unsigned less-than — expanded via CMP+SBB then branch-based setcc
define i16 @cmp_ult(i32 %a, i32 %b) #0 {
; CHECK-LABEL: cmp_ult:
; CHECK: sbbw
; CHECK: jb
; CHECK: retw
  %r = icmp ult i32 %a, %b
  %z = zext i1 %r to i16
  ret i16 %z
}

attributes #0 = { nounwind }
