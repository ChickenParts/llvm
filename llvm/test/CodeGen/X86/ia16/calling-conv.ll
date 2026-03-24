; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; Near cdecl: args on stack with 2-byte slots
; Args at BP+4 (saved BP + return address) and BP+6
define i16 @add_args(i16 %a, i16 %b) #0 {
; CHECK-LABEL: add_args:
; CHECK: pushw %bp
; CHECK: 4(%bp)
; CHECK: 6(%bp)
; CHECK: retw
  %r = add i16 %a, %b
  ret i16 %r
}

; Return i16 in AX
define i16 @ret_val() #0 {
; CHECK-LABEL: ret_val:
; CHECK: movw $100, %ax
; CHECK: retw
  ret i16 100
}

; Direct function call
declare void @external()
define void @caller() #0 {
; CHECK-LABEL: caller:
; CHECK: callw external
; CHECK: retw
  call void @external()
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
