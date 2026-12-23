; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s --check-prefix=CHECK-8086
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -O0 < %s | FileCheck %s --check-prefix=CHECK-386

; Verify that -mcpu=8086 does NOT emit 80386+ instructions (SETcc, MOVZX, SHLD/SHRD)
; and that -mcpu=i386 still uses the efficient 386+ instructions.

;--- i32 shift: dword shift vs word-pair expansion ---

define i32 @test_shift_i32(i32 %a) #0 {
; CHECK-8086-LABEL: test_shift_i32:
; CHECK-8086-NOT: shldw
; CHECK-8086-NOT: shrdw
; CHECK-8086: shrw
; CHECK-8086: shlw
; CHECK-8086: orw
; CHECK-8086: retw
;
; CHECK-386-LABEL: test_shift_i32:
; CHECK-386: movl 4(%bp), %ecx
; CHECK-386: shrl $11, %ecx
; CHECK-386: retw
  %shl = shl i32 %a, 5
  ret i32 %shl
}

;--- SETcc vs branch sequence ---

define i8 @test_setcc(i16 %a, i16 %b) #0 {
; CHECK-8086-LABEL: test_setcc:
; CHECK-8086-NOT: sete
; CHECK-8086-NOT: setne
; CHECK-8086: je
; CHECK-8086: retw
;
; CHECK-386-LABEL: test_setcc:
; CHECK-386: sete
; CHECK-386: retw
  %cmp = icmp eq i16 %a, %b
  %res = zext i1 %cmp to i8
  ret i8 %res
}

;--- MOVZX vs manual zero-extend ---

define i16 @test_zext(i8 %a) #0 {
; CHECK-8086-LABEL: test_zext:
; CHECK-8086-NOT: movzbl
; CHECK-8086-NOT: movzbw
; CHECK-8086: movb $0, %ah
; CHECK-8086: retw
;
; CHECK-386-LABEL: test_zext:
; CHECK-386: movzbw
; CHECK-386: retw
  %ext = zext i8 %a to i16
  ret i16 %ext
}

;--- MOVSX vs CBW ---

define i16 @test_sext(i8 %a) #0 {
; CHECK-8086-LABEL: test_sext:
; CHECK-8086-NOT: movsbl
; CHECK-8086-NOT: movsbw
; CHECK-8086: cbtw
; CHECK-8086: retw
;
; CHECK-386-LABEL: test_sext:
; CHECK-386: movsbw
; CHECK-386: retw
  %ext = sext i8 %a to i16
  ret i16 %ext
}

attributes #0 = { nounwind }
