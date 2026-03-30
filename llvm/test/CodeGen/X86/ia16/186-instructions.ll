; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s --check-prefix=CHECK-8086
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O0 < %s | FileCheck %s --check-prefix=CHECK-186

; Verify that 80186+ instructions are only emitted with -mcpu=80186 or later,
; and that 8086 uses expanded sequences instead.

;--- PUSH immediate: 80186+ uses PUSH imm16, 8086 must use MOV+PUSH ---

declare void @use_stack()

define void @test_push_imm() #0 {
; CHECK-8086-LABEL: test_push_imm:
; CHECK-8086-NOT: pushw $1234
;
; CHECK-186-LABEL: test_push_imm:
; CHECK-186: pushw $1234
  call void @use_stack()
  %p = alloca i16
  store i16 1234, ptr %p
  call void @use_stack()
  ret void
}

;--- Three-operand IMUL: 80186+ uses IMUL reg,reg,imm ---

define i16 @test_imul_imm(i16 %a) #0 {
; CHECK-8086-LABEL: test_imul_imm:
; CHECK-8086-NOT: imulw
;
; CHECK-186-LABEL: test_imul_imm:
; CHECK-186: imulw
  %r = mul i16 %a, 17
  ret i16 %r
}

attributes #0 = { nounwind }
