; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; Basic function — pure 16-bit output
define i16 @return_42() #0 {
; CHECK-LABEL: return_42:
; CHECK: movw $42, %ax
; CHECK: retw
  ret i16 42
}

; Addition
define i16 @add(i16 %a, i16 %b) #0 {
; CHECK-LABEL: add:
; CHECK: addw
; CHECK: retw
  %r = add i16 %a, %b
  ret i16 %r
}

; Subtraction
define i16 @sub(i16 %a, i16 %b) #0 {
; CHECK-LABEL: sub:
; CHECK: subw
; CHECK: retw
  %r = sub i16 %a, %b
  ret i16 %r
}

; Bitwise AND
define i16 @band(i16 %a, i16 %b) #0 {
; CHECK-LABEL: band:
; CHECK: andw
; CHECK: retw
  %r = and i16 %a, %b
  ret i16 %r
}

; 8-bit addition
define i8 @add8(i8 %a, i8 %b) #0 {
; CHECK-LABEL: add8:
; CHECK: addb
; CHECK: retw
  %r = add i8 %a, %b
  ret i8 %r
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
