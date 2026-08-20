; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK-8086
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK-186

; Verify that 80186 encodings are selected only for an 80186-or-newer CPU and
; that the 8086 path retains an encodable expansion.

declare void @take_i16(i16)

; A constant stack argument is a real opportunity for PUSH imm16.
define void @test_push_imm() #0 {
; CHECK-8086-LABEL: test_push_imm:
; CHECK-8086-NOT: pushw $1234
; CHECK-8086: movw $1234
; CHECK-8086: pushw
;
; CHECK-186-LABEL: test_push_imm:
; CHECK-186: pushw $1234
  call void @take_i16(i16 1234)
  ret void
}

; Three-operand IMUL is an 80186 instruction.  The baseline expands constant
; multiplication into 8086 arithmetic.
define i16 @test_imul_imm(i16 %a) #0 {
; CHECK-8086-LABEL: test_imul_imm:
; CHECK-8086-NOT: imulw $17
;
; CHECK-186-LABEL: test_imul_imm:
; CHECK-186: imulw $17
  %r = mul i16 %a, 17
  ret i16 %r
}

; Arbitrary immediate shift counts use C0/C1 on 80186+.  The 8086 must use
; count-one shifts or CL and must not emit the newer immediate encoding.
define i16 @test_shift_imm(i16 %a) #0 {
; CHECK-8086-LABEL: test_shift_imm:
; CHECK-8086-NOT: shlw $4
; CHECK-8086: shlw
;
; CHECK-186-LABEL: test_shift_imm:
; CHECK-186: shlw $4
  %r = shl i16 %a, 4
  ret i16 %r
}

attributes #0 = { nounwind }
